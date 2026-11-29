import Foundation

/// Only SibApp-validated entitlements may unlock Pro. Callback URLs are untrusted input.
public struct ProEntitlement: Codable, Equatable, Sendable {
    public let packageID: String
    public let expiresAt: Date
    public let verifiedAt: Date
    public init(packageID: String, expiresAt: Date, verifiedAt: Date) {
        self.packageID = packageID; self.expiresAt = expiresAt; self.verifiedAt = verifiedAt
    }
    public func isActive(at date: Date = .now) -> Bool {
        // Cache only SibApp's actual expiry; reject future verification times (clock rollback).
        !packageID.isEmpty && verifiedAt <= date.addingTimeInterval(300)
            && expiresAt > date
    }
}

public enum SibAppLink {
    public static func purchaseURL(packageID: String, payload: String) -> URL? {
        guard !packageID.isEmpty else { return nil }
        var components = URLComponents()
        components.scheme = "sibapp"; components.host = "package_purchase"
        components.queryItems = [URLQueryItem(name: "package", value: packageID), URLQueryItem(name: "developer_payload", value: payload)]
        return components.url
    }

    public static func purchaseID(from url: URL) -> String? {
        guard url.scheme?.lowercased() == "metro",
              let c = URLComponents(url: url, resolvingAgainstBaseURL: false),
              c.user == nil, c.password == nil, c.port == nil, c.fragment == nil,
              c.host == "sibapp" || c.host == "" || c.host == nil,
              c.path == "" || c.path == "/" else { return nil }
        let values = (c.queryItems ?? []).filter { $0.name == "purchase_id" }
        guard values.count == 1, let id = values.first?.value,
              !id.isEmpty, id.count <= 128,
              id.unicodeScalars.allSatisfy({ CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_").contains($0) }) else { return nil }
        return id
    }
}

public enum IranianPhone {
    public static func normalize(_ input: String) -> String? {
        let digits = input.compactMap { c -> String? in
            if let n = c.wholeNumberValue { return String(n) }
            if c == "+" || c == " " || c == "-" || c == "(" || c == ")" { return "" }
            return nil
        }.joined()
        // Reject letters rather than silently discarding them.
        guard input.allSatisfy({ $0.wholeNumberValue != nil || "+ -()".contains($0) }) else { return nil }
        var result = digits
        if result.hasPrefix("0098") { result = "0" + result.dropFirst(4) }
        else if result.hasPrefix("98") { result = "0" + result.dropFirst(2) }
        else if result.count == 10 && result.hasPrefix("9") { result = "0" + result }
        guard result.count == 11, result.hasPrefix("09") else { return nil }
        return result
    }
}
