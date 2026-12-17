import CryptoKit
import Foundation
import Security
import TVServices

struct ShelfEntry: Codable, Equatable {
    let token: String
    let title: String
    let artwork: URL
    let progress: Int

    static func image(_ source: String, id: String) -> URL? {
        // Never give the system a signed stream, an addon endpoint or a private server URL.
        if let url = URL(string: source), url.scheme == "https",
           ["image.tmdb.org", "images.metahub.space", "live.metahub.space"].contains(url.host),
           url.user == nil, url.password == nil, url.port == nil,
           url.query == nil, url.fragment == nil, source.count <= 200,
           (url.path.hasPrefix("/background/") || url.path.hasPrefix("/t/p/")) {
            return url
        }
        guard id.range(of: "^tt[0-9]{5,12}$", options: .regularExpression) != nil else { return nil }
        return URL(string: "https://live.metahub.space/background/medium/\(id)/img")
    }
}

struct ShelfSnapshot: Codable, Equatable {
    let watching: Bool
    var items: [ShelfEntry]

    static var query: [String: Any]? {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "MPGCShelfGroup") as? String,
              group.hasSuffix(".topshelf") else { return nil }
        return [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccessGroup as String: group,
            kSecAttrService as String: "MPGC.TopShelf.v1",
            kSecAttrAccount as String: "cards",
            kSecAttrSynchronizable as String: false
        ]
    }

    static func read() -> Self? {
        guard var query else { return nil }
        query[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }
}

#if !MP_EXTENSION
@objc(MPShelfPublisher)
final class ShelfPublisher: NSObject {
    private static let queue = DispatchQueue(label: "tv.mpgc.shelf", qos: .utility)
    private static var last: ShelfSnapshot?

    @objc static func token(_ identity: String) -> String {
        SHA256.hash(data: Data(identity.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    @objc static func publish(_ rows: [[String: Any]], watching: Bool) {
        let entries = rows.compactMap { row -> ShelfEntry? in
            guard let token = row["token"] as? String, let title = row["title"] as? String,
                  let id = row["id"] as? String, let image = row["image"] as? String,
                  let artwork = ShelfEntry.image(image, id: id) else { return nil }
            return ShelfEntry(token: token, title: String(title.prefix(80)), artwork: artwork,
                              progress: min(100, max(0, row["pct"] as? Int ?? 0)))
        }
        queue.async {
            guard var query = ShelfSnapshot.query else { return }
            var snapshot = ShelfSnapshot(watching: watching, items: Array(entries.prefix(12)))
            let encoder = JSONEncoder()
            // Keep the Keychain item small even with long, localized titles.
            while let data = try? encoder.encode(snapshot), data.count > 3800 {
                snapshot.items.removeLast()
            }
            guard last != snapshot, let data = try? encoder.encode(snapshot) else { return }
            var status: OSStatus
            if snapshot.items.isEmpty {
                status = SecItemDelete(query as CFDictionary)
                if status == errSecItemNotFound { status = errSecSuccess }
            } else {
                status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
                if status == errSecItemNotFound {
                    query[kSecValueData as String] = data
                    query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
                    status = SecItemAdd(query as CFDictionary, nil)
                }
            }
            guard status == errSecSuccess else {
                NSLog("MPGC Top Shelf status %d", status)
                return
            }
            last = snapshot
            DispatchQueue.main.async { TVTopShelfContentProvider.topShelfContentDidChange() }
        }
    }
}
#endif
