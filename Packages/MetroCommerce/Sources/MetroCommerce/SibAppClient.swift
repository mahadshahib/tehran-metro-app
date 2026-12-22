import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum SibAppError: Error, Equatable {
    case invalidPhone, invalidResponse, invalidPurchase, purchaseNotOwned, unavailable(Int), paginationLimit
}

/// Native SibApp-only integration. No Metro account, OTP service or application backend.
public struct SibAppClient: Sendable {
    public let applicationID: String
    public let packageIDs: Set<String>
    private let secret: String
    private let session: URLSession

    public init(secret: String, applicationID: String, packageID: String, session: URLSession? = nil) {
        self.init(secret: secret, applicationID: applicationID, packageIDs: [packageID], session: session)
    }

    public init(secret: String, applicationID: String, packageIDs: Set<String>, session: URLSession? = nil) {
        self.secret = secret; self.applicationID = applicationID; self.packageIDs = packageIDs
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = session ?? URLSession(configuration: configuration, delegate: SibAppSessionDelegate(), delegateQueue: nil)
    }

    public func restore(phone: String, purchaseID: String? = nil, at now: Date = .now) async throws -> ProEntitlement? {
        guard let phone = IranianPhone.normalize(phone) else { throw SibAppError.invalidPhone }
        var purchases: [Purchase] = []
        var complete = false
        for page in 1...100 {
            let result: PurchasePage = try await get("purchase/by_phone_number/\(phone)?page=\(page)&per_page=100")
            purchases += result.list
            if !result.meta.hasNext { complete = true; break }
        }
        guard complete else { throw SibAppError.paginationLimit }
        var best: ProEntitlement?
        var firstError: Error?
        for purchase in purchases where matches(purchase.target, requirePackage: true) {
            // One broken or cancelled purchase must not hide a paid one.
            do {
                if let found = try await entitlement(for: purchase, at: now), found.expiresAt > best?.expiresAt ?? .distantPast { best = found }
            } catch { firstError = firstError ?? error }
        }
        if let best { return best }
        if let firstError { throw firstError }
        // The callback's purchase is only a hint: it matters when this number has nothing active.
        if let purchaseID, !purchases.contains(where: { $0.id.value == purchaseID }) { throw SibAppError.purchaseNotOwned }
        return nil
    }

    private func entitlement(for purchase: Purchase, at now: Date) async throws -> ProEntitlement? {
        let id = purchase.id.value
        guard Self.isValidID(id) else { throw SibAppError.invalidPurchase }
        let validated: Purchase = try await get("purchase/\(id)/validate")
        guard validated.id.value == id, matches(validated.target, requirePackage: true),
              validated.target.package?.id.value == purchase.target.package?.id.value else { throw SibAppError.invalidPurchase }
        let subscription: Subscription = try await get("purchase/\(id)/subscription")
        // The official subscription example omits target.package; Validate proves it above.
        guard matches(subscription.target, requirePackage: false),
              subscription.target.package == nil || subscription.target.package?.id.value == validated.target.package?.id.value,
              let start = Self.parseDate(subscription.start), let end = Self.parseDate(subscription.end),
              end > start else { throw SibAppError.invalidResponse }
        // `start` may be ahead of this device: a slow clock right after paying, or a queued renewal.
        return end > now ? ProEntitlement(packageID: validated.target.package!.id.value, expiresAt: end, verifiedAt: now) : nil
    }

    /// Prices and lengths of the configured, enabled packages (Get Application Packages).
    public func packages() async throws -> [SibAppPackage] {
        let page: PackagePage = try await get("application/\(applicationID)/package?page=1&per_page=50")
        return page.list.filter { $0.isEnable && packageIDs.contains($0.id.value) }
            .map { SibAppPackage(id: $0.id.value, priceToman: $0.price, lengthDays: $0.length) }
    }

    private func matches(_ target: Target, requirePackage: Bool) -> Bool {
        guard target.application.id.value == applicationID else { return false }
        if let package = target.package { return packageIDs.contains(package.id.value) }
        return !requirePackage
    }

    private func get<T: Decodable>(_ path: String) async throws -> T {
        guard let url = URL(string: "https://api.sibapp.net/api/v1/" + path) else { throw SibAppError.invalidResponse }
        var request = URLRequest(url: url)
        request.timeoutInterval = 25
        request.setValue(secret, forHTTPHeaderField: "Secret-Key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw SibAppError.invalidResponse }
        guard (200..<300).contains(response.statusCode) else { throw SibAppError.unavailable(response.statusCode) }
        guard data.count <= 2_000_000 else { throw SibAppError.invalidResponse }
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch { throw SibAppError.invalidResponse }
    }

    public static func parseDate(_ value: String) -> Date? {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: value) { return date }
        iso.formatOptions = [.withInternetDateTime]
        if let date = iso.date(from: value) { return date }
        // Official SibApp examples use offset-free dates. Interpret these in Tehran.
        for format in ["yyyy-MM-dd'T'HH:mm:ss.SSSSSS", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm:ss"] {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.calendar = Calendar(identifier: .gregorian)
            formatter.timeZone = TimeZone(identifier: "Asia/Tehran")
            formatter.dateFormat = format
            formatter.isLenient = false
            if let date = formatter.date(from: value) { return date }
        }
        return nil
    }
    private static func isValidID(_ id: String) -> Bool {
        !id.isEmpty && id.count <= 128 && id.unicodeScalars.allSatisfy { CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_").contains($0) }
    }
}

private struct Identifier: Decodable, Sendable {
    let value: String
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let string = try? c.decode(String.self) { value = string }
        else { value = String(try c.decode(Int.self)) }
    }
}
private struct Target: Decodable {
    struct Reference: Decodable { let id: Identifier }
    let application: Reference
    let package: Reference?
}
private struct Purchase: Decodable { let id: Identifier; let target: Target }
private struct Subscription: Decodable { let start: String; let end: String; let target: Target }
public struct SibAppPackage: Codable, Equatable, Sendable {
    public let id: String
    public let priceToman: Int
    public let lengthDays: Int
    public init(id: String, priceToman: Int, lengthDays: Int) { self.id = id; self.priceToman = priceToman; self.lengthDays = lengthDays }
    /// Whole-percent saving of `self` versus paying `monthly` repeatedly, rounded down so it never overclaims.
    public func savingPercent(comparedTo monthly: SibAppPackage) -> Int {
        guard lengthDays > 0, monthly.lengthDays > 0, monthly.priceToman > 0 else { return 0 }
        let monthlyCost = Double(monthly.priceToman) * Double(lengthDays) / Double(monthly.lengthDays)
        return max(0, Int((1 - Double(priceToman) / monthlyCost) * 100))
    }
}
private struct PackagePage: Decodable {
    struct Item: Decodable {
        let id: Identifier; let price: Int; let length: Int; let isEnable: Bool
        enum CodingKeys: String, CodingKey { case id, price, length, isEnable = "is_enable" }
    }
    let list: [Item]
}
private struct PurchasePage: Decodable {
    struct Meta: Decodable {
        let hasNext: Bool
        enum CodingKeys: String, CodingKey { case hasNext = "has_next" }
    }
    let list: [Purchase]
    let meta: Meta
}

/// Keep the Secret-Key within SibApp's API origin if the provider ever redirects.
private final class SibAppSessionDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(request.url?.scheme == "https" && request.url?.host == "api.sibapp.net" ? request : nil)
    }
}
