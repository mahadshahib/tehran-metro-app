import Foundation
import Observation
import Security
import MetroDomain
import MetroCommerce

/// Device-local credentials and verified cache are kept in Keychain, never preferences.
enum MetroKeychain {
    static func read(_ key: String) -> Data? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.tehranmetro.pro", kSecAttrAccount as String: key, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }
    @discardableResult static func write(_ data: Data?, key: String) -> Bool {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.tehranmetro.pro", kSecAttrAccount as String: key]
        guard let data else { SecItemDelete(query as CFDictionary); return true }
        let attributes: [String: Any] = [kSecValueData as String: data, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound { return SecItemAdd(query.merging(attributes) { _, new in new } as CFDictionary, nil) == errSecSuccess }
        return status == errSecSuccess
    }
}

@MainActor @Observable
final class SubscriptionStore {
    private(set) var entitlement: ProEntitlement?
    private(set) var phone: String?
    private(set) var busy = false
    var message: String?
    var showPaywall = false
    private var visiblePaywalls = 0
    func paywallAppeared() { visiblePaywalls += 1 }
    func paywallDisappeared() { visiblePaywalls = max(0, visiblePaywalls - 1) }
    private var pendingPurchaseID: String?
    private var lastRefresh: Date?
    private let client: SibAppClient?
    struct Product: Identifiable {
        let id: String
        let annual: Bool
    }
    private(set) var products: [Product] = []
    /// Live prices from SibApp, cached for offline display. Empty until the first successful fetch.
    private(set) var prices: [String: SibAppPackage] = {
        guard let data = UserDefaults.standard.data(forKey: "sibapp.packages"),
              let list = try? JSONDecoder().decode([SibAppPackage].self, from: data) else { return [:] }
        return Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }()
    var annualSaving: Int? {
        guard let annual = products.first(where: \.annual).flatMap({ prices[$0.id] }),
              let monthly = products.first(where: { !$0.annual }).flatMap({ prices[$0.id] }) else { return nil }
        let saving = annual.savingPercent(comparedTo: monthly)
        return saving > 0 ? saving : nil
    }
    var selectedProductID = ""
    private let decoder: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }()

    init() {
        func config(_ key: String) -> String {
            let value = Bundle.main.object(forInfoDictionaryKey: key) as? String ?? ""
            return value.hasPrefix("$(") ? "" : value.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let secret = config("SibAppSecretKey")
        let applicationID = config("SibAppApplicationID")
        let monthly = config("SibAppMonthlyPackageID")
        let annual = config("SibAppAnnualPackageID")
        var available: [Product] = []
        if !monthly.isEmpty { available.append(Product(id: monthly, annual: false)) }
        if !annual.isEmpty { available.append(Product(id: annual, annual: true)) }
        products = available
        selectedProductID = (available.first(where: \.annual) ?? available.first)?.id ?? ""
        client = !secret.isEmpty && !applicationID.isEmpty && !available.isEmpty
            ? SibAppClient(secret: secret, applicationID: applicationID, packageIDs: Set(available.map(\.id))) : nil
        phone = MetroKeychain.read("phone").flatMap { String(data: $0, encoding: .utf8) }
        pendingPurchaseID = MetroKeychain.read("pendingPurchase").flatMap { String(data: $0, encoding: .utf8) }
        entitlement = MetroKeychain.read("entitlement").flatMap { try? decoder.decode(ProEntitlement.self, from: $0) }
        #if DEBUG
        // A `-debug.forcePro YES` launch argument lasts one launch; keep it so the app stays unlocked from the Home Screen.
        if debugForcePro { UserDefaults.standard.set(true, forKey: "debug.forcePro") }
        #endif
        // Panel prices (toman) until SibApp's package list loads; a live fetch replaces them.
        for product in available where prices[product.id] == nil {
            prices[product.id] = product.annual ? SibAppPackage(id: product.id, priceToman: 999_000, lengthDays: 360)
                                                : SibAppPackage(id: product.id, priceToman: 99_000, lengthDays: 30)
        }
    }

    #if DEBUG
    /// Debug builds only: unlock Pro without SibApp for testing. Also set by launch argument `-debug.forcePro YES`.
    var debugForcePro = UserDefaults.standard.bool(forKey: "debug.forcePro") {
        didSet { UserDefaults.standard.set(debugForcePro, forKey: "debug.forcePro") }
    }
    var isPro: Bool { debugForcePro || isPaidPro }
    #else
    var isPro: Bool { isPaidPro }
    #endif
    private var isPaidPro: Bool { phone != nil && products.contains(where: { $0.id == entitlement?.packageID }) && entitlement?.isActive() == true }
    var isSignedIn: Bool { phone != nil }
    var isConfigured: Bool { client != nil }

    func load(language: AppLanguage) async {
        if let client {
            do {
                let list = try await client.packages()
                if !list.isEmpty {
                    prices = Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
                    UserDefaults.standard.set(try? JSONEncoder().encode(list), forKey: "sibapp.packages")
                }
            } catch { NSLog("SibApp packages unavailable: \(error)") }
        }
        if isSignedIn { await refresh(language: language, force: true) }
    }

    func usePhone(_ number: String, language: AppLanguage) async {
        guard !busy else { return }
        guard let normalized = IranianPhone.normalize(number) else {
            message = ProCopy.text("Enter a valid Iranian mobile number.", "شماره موبایل ایران را درست وارد کنید.", language); return
        }
        guard MetroKeychain.write(Data(normalized.utf8), key: "phone") else {
            message = ProCopy.text("Could not save your number. Please try again.", "شماره ذخیره نشد. دوباره تلاش کنید.", language); return
        }
        if phone != normalized { entitlement = nil; MetroKeychain.write(nil, key: "entitlement") }
        phone = normalized; message = nil; lastRefresh = nil
        await refresh(language: language, force: true)
    }

    func purchaseURL() -> URL? {
        guard isConfigured, phone != nil else { return nil }
        guard products.contains(where: { $0.id == selectedProductID }) else { return nil }
        return SibAppLink.purchaseURL(packageID: selectedProductID, payload: UUID().uuidString)
    }

    func handle(_ url: URL, language: AppLanguage) async {
        guard let id = SibAppLink.purchaseID(from: url) else { return }
        pendingPurchaseID = id
        MetroKeychain.write(Data(id.utf8), key: "pendingPurchase")
        if visiblePaywalls == 0 && !isPro { showPaywall = true }
        // A callback is a hint; validate against purchases returned for the entered phone.
        if isSignedIn { await refresh(language: language, force: true) }
    }

    func refresh(language: AppLanguage, force: Bool = false) async {
        guard !busy, let phone, let client else { return }
        // Only throttle once Pro is on: someone coming back from paying in SibApp must be checked right away.
        if !force, isPro, let lastRefresh, Date.now.timeIntervalSince(lastRefresh) < 300 { return }
        let pending = pendingPurchaseID
        busy = true
        defer {
            busy = false
            if let next = pendingPurchaseID, next != pending {
                Task { await refresh(language: language, force: true) }
            }
        }
        do {
            let result = try await client.restore(phone: phone, purchaseID: pending)
            guard self.phone == phone else { return }
            entitlement = result
            let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
            MetroKeychain.write(try result.map { try encoder.encode($0) }, key: "entitlement")
            // A second callback might have arrived while verification was in flight.
            if pendingPurchaseID == pending {
                pendingPurchaseID = nil; MetroKeychain.write(nil, key: "pendingPurchase")
            }
            lastRefresh = .now
            message = isPro ? ProCopy.text("Metro Pro is ready. Have a great trip!", "مترو پرو فعال شد. سفر خوبی داشته باشید!", language)
                : ProCopy.text("No active subscription was found for this number.", "اشتراک فعالی برای این شماره پیدا نشد.", language)
        } catch {
            guard self.phone == phone else { return }
            if error as? SibAppError == .purchaseNotOwned {
                message = ProCopy.text("This purchase was not found for this number. Enter the number used in SibApp or restore all purchases.", "این خرید برای این شماره پیدا نشد. شماره حساب سیب‌اپ را وارد کنید یا بازیابی خریدها را بزنید.", language)
            } else {
                message = ProCopy.text("Could not check SibApp right now. Check your connection and try again; your purchase is safe.", "در حال حاضر امکان بررسی سیب‌اپ نیست. اینترنت را بررسی و دوباره تلاش کنید؛ خرید شما محفوظ است.", language)
            }
        }
    }

    func restore(language: AppLanguage) async {
        guard !busy else { return }
        pendingPurchaseID = nil; MetroKeychain.write(nil, key: "pendingPurchase")
        await refresh(language: language, force: true)
    }

    func signOut() {
        phone = nil; entitlement = nil; message = nil; lastRefresh = nil; pendingPurchaseID = nil
        for key in ["session", "phone", "entitlement", "pendingPurchase"] { MetroKeychain.write(nil, key: key) }
    }
    func couldNotOpen(language: AppLanguage) {
        message = ProCopy.text("Install SibApp to continue with your purchase.", "برای خرید اشتراک، سیب‌اپ را نصب کنید.", language)
    }
}
