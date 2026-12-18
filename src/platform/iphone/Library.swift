import CryptoKit
import Foundation
import Security
import SwiftUI

typealias Fields = [String: Any]
extension Dictionary where Key == String, Value == Any {
  func str(_ key: String) -> String { self[key] as? String ?? "" }
  func list(_ key: String) -> [Fields] { self[key] as? [Fields] ?? [] }
}
struct Film: Identifiable, Codable, Hashable {
  let id, type, name, poster, background, synopsis, year: String
  init?(_ f: Fields) {
    id = f.str("id").isEmpty ? f.str("_id") : f.str("id")
    name = f.str("name")
    guard !id.isEmpty, !name.isEmpty else { return nil }
    type = f.str("type") == "series" ? "series" : "movie"
    poster = f.str("poster")
    background = f.str("background")
    synopsis = f.str("description")
    year = f.str("releaseInfo")
  }
}
struct Shelf: Identifiable {
  let name: String
  let films: [Film]
  var id: String { name }
}
struct Choice: Identifiable {
  var id: String { hash.isEmpty ? address : hash + String(index ?? -1) }
  let label, address, hash: String
  let index: Int?
  let trackers: [String]
  init(loopback: URL) {
    address = loopback.absoluteString
    hash = ""
    label = "Directo"
    index = nil
    trackers = []
  }
  init?(_ raw: Fields) {
    hash = raw.str("infoHash").lowercased()
    address = raw.str("url")
    guard
      hash.isEmpty
        ? URL(string: address)?.scheme == "https"
        : hash.count == 40 && hash.allSatisfy({ $0.isHexDigit && $0.isASCII })
    else { return nil }
    label = [raw.str("name"), raw.str("title"), raw.str("description")].filter { !$0.isEmpty }
      .joined(separator: " · ")
    index = raw["fileIdx"] as? Int
    trackers = (raw["sources"] as? [String] ?? []).filter { $0.hasPrefix("tracker:") }.map {
      String($0.dropFirst(8))
    }
  }
  func rank(_ lang: String) -> Int {
    let v = label.lowercased()
    let tags =
      lang == "es"
      ? ["castellano", "español", "spanish", "🇪🇸", " spa", "es-es"]
      : ["english", "inglés", "🇺🇸", "🇬🇧", " eng"]
    let language = tags.contains(where: v.contains) ? 100 : 0
    let quality =
      v.contains("4k") || v.contains("2160")
      ? 40 : v.contains("1080") ? 30 : v.contains("720") ? 20 : 0
    return language + quality + (hash.isEmpty ? 5 : 0)
  }
}
enum Service {
  static let base = "https://v3-cinemeta.strem.io"
  static let platforms = ["nfx", "dnp", "hbm", "atp", "amp"]
  static let names = ["Netflix", "Disney+", "HBO Max", "Apple TV", "Prime Video"]
  static func fetch(_ path: String, _ body: Fields? = nil) async throws -> Data {
    guard let url = URL(string: path), url.scheme == "https", url.user == nil else {
      throw URLError(.badURL)
    }
    var req = URLRequest(url: url, timeoutInterval: 14)
    if let body {
      req.httpMethod = "POST"
      req.httpBody = try JSONSerialization.data(withJSONObject: body)
      req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    }
    let (data, r) = try await URLSession.shared.data(for: req)
    guard (r as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
    return data
  }
  static func json(_ path: String, _ body: Fields? = nil) async -> Fields {
    guard let data = try? await fetch(path, body) else { return [:] }
    return (try? JSONSerialization.jsonObject(with: data)) as? Fields ?? [:]
  }
  static func call(_ name: String, _ body: Fields) async -> Fields {
    await json("https://api.strem.io/api/" + name, body)
  }
  static func catalog(_ type: String, _ group: String, query: String = "") async -> [Film] {
    let search = query.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
    let extra = !query.isEmpty ? "/search=" + search : group == "Anime" ? "/genre=Anime" : ""
    let host = base
    let category = group == "Novedades" ? "last-videos" : "top"
    let data = await json("\(host)/catalog/\(type)/\(category)\(extra).json")
    return data.list("metas").compactMap(Film.init)
  }
  static func platform(_ code: String, type: String, query: String, history: [String]) async
    -> [Shelf]
  {
    let path =
      "https://7a82163c306e-stremio-netflix-catalog-addon.baby-beamup.club/catalog/\(type)/\(code).json"
    guard let data = try? await fetch(path) else { return [] }
    let items = MPGCTitles(data, type)
    let filtered = MPGCFilter(items, query, nil, nil)
    let format = type == "movie" ? "Películas" : "Series"
    let list = MPGCSections(filtered, format, nil, nil, Set(history)) as? [Fields] ?? []
    return list.map { Shelf(name: $0.str("name"), films: $0.list("items").compactMap(Film.init)) }
  }
  static func streams(
    _ film: Film, _ episode: String, _ addons: [String], _ mask: Int, _ lang: String
  ) async -> [Choice] {
    await withTaskGroup(of: [Choice].self) { tasks in
      for addon in addons {
        tasks.addTask {
          let body = await json(addon + "/stream/" + film.type + "/" + episode + ".json")
          return body.list("streams").compactMap(Choice.init)
        }
      }
      if mask != 0, let video = MPVideo(film.type, episode) {
        tasks.addTask {
          let batch = await MPSourceBatch.find(
            MPTitle(video, name: film.name, year: Int(film.year.prefix(4))), mask: mask,
            using: MPSourceHTTP.shared)
          return batch.streams.values.flatMap { s -> [Choice] in
            let rows = (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [Fields] ?? []
            return rows.compactMap(Choice.init)
          }
        }
      }
      var all = [Choice]()
      var seen = Set<String>()
      for await values in tasks { all += values }
      return all.sorted { $0.rank(lang) > $1.rank(lang) }.filter { seen.insert($0.id).inserted }
    }
  }
}
enum SessionKey {
  static var query: Fields {
    [
      kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "tv.mpgc.iphone",
      kSecAttrAccount as String: "session",
    ]
  }
  static func read() -> String? {
    var q = query
    q[kSecReturnData as String] = true
    var item: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess, let d = item as? Data
    else { return nil }
    return String(data: d, encoding: .utf8)
  }
  static func save(_ token: String?) {
    SecItemDelete(query as CFDictionary)
    guard let token else { return }
    var q = query
    q[kSecValueData as String] = Data(token.utf8)
    q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    SecItemAdd(q as CFDictionary, nil)
  }
}
@MainActor final class Library: ObservableObject {
  @Published var signedIn = SessionKey.read() != nil
  @Published var addons = [String]()
  @Published var films = [Film]()
  @Published var history = [Film]()
  @Published var message = ""
  private var namespace = UserDefaults.standard.string(forKey: "namespace") ?? "account"
  var account: String { signedIn ? namespace : "guest" }
  func restore() {
    let read = { (key: String) -> [Film] in
      guard let d = UserDefaults.standard.data(forKey: self.account + key) else { return [] }
      return (try? JSONDecoder().decode([Film].self, from: d)) ?? []
    }
    films = read("films")
    history = read("history")
  }
  func persist() {
    UserDefaults.standard.set(try? JSONEncoder().encode(films), forKey: account + "films")
    UserDefaults.standard.set(try? JSONEncoder().encode(history), forKey: account + "history")
  }
  func toggle(_ film: Film) {
    if films.contains(where: { $0.id == film.id }) {
      films.removeAll { $0.id == film.id }
    } else {
      films.insert(film, at: 0)
    }
    persist()
  }
  func played(_ film: Film, _ episode: String) {
    history.removeAll { $0.id == film.id }
    history.insert(film, at: 0)
    UserDefaults.standard.set(episode, forKey: account + film.id + ".episode")
    persist()
  }
  func login(_ email: String, _ password: String) async {
    let r = await Service.call("login", ["email": email, "password": password])
    guard let key = (r["result"] as? Fields)?["authKey"] as? String else {
      message = "No se pudo iniciar sesión. Revisa la cuenta o la conexión."
      return
    }
    namespace = SHA256.hash(data: Data(email.lowercased().utf8)).map { String(format: "%02x", $0) }
      .joined()
    UserDefaults.standard.set(namespace, forKey: "namespace")
    SessionKey.save(key)
    signedIn = true
    restore()
    await sync()
  }
  func sync() async {
    guard let key = SessionKey.read() else { return }
    let reply = await Service.call("addonCollectionGet", ["authKey": key, "update": true])
    guard key == SessionKey.read(), let response = reply["result"] as? Fields else {
      message = "No se han podido sincronizar los complementos."
      return
    }
    addons = response.list("addons").compactMap { addon in
      let u = addon.str("transportUrl")
      guard u.hasPrefix("https://"), u.hasSuffix("/manifest.json") else { return nil }
      let resources = (addon["manifest"] as? Fields)?["resources"] as? [Any] ?? []
      guard
        resources.contains(where: {
          ($0 as? String) == "stream" || ($0 as? Fields)?.str("name") == "stream"
        })
      else { return nil }
      return String(u.dropLast(14))
    }
    let r = await Service.call(
      "datastoreGet", ["authKey": key, "collection": "libraryItem", "all": true, "ids": []])
    guard key == SessionKey.read() else { return }
    for item in r.list("result") where item["removed"] as? Bool != true {
      guard let film = Film(item) else { continue }
      if !films.contains(where: { $0.id == film.id }) { films.append(film) }
      if let state = item["state"] as? Fields, let ms = state["timeOffset"] as? Double, ms > 0 {
        let video = state.str("video_id").isEmpty ? film.id : state.str("video_id")
        if !history.contains(where: { $0.id == film.id }) {
          history.append(film)
          UserDefaults.standard.set(video, forKey: account + film.id + ".episode")
          UserDefaults.standard.set(ms / 1000, forKey: account + video + ".time")
        }
      }
    }
    message = ""
    persist()
  }
  func logout() {
    SessionKey.save(nil)
    addons = []
    signedIn = false
    message = ""
    restore()
  }
}
