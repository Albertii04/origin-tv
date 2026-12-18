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
  let sourceName, sourceTitle, filename: String
  let videoSize: Double
  let cacheHint: Int32
  let index: Int?
  let trackers: [String]
  init(loopback: URL) {
    address = loopback.absoluteString
    hash = ""
    label = "Directo"
    sourceName = ""
    sourceTitle = "Directo"
    filename = ""
    videoSize = 0
    cacheHint = -1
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
    let hints = raw["behaviorHints"] as? Fields ?? [:]
    sourceName = raw.str("name")
    sourceTitle = raw["description"] as? String ?? raw.str("title")
    filename = hints.str("filename")
    videoSize = (hints["videoSize"] as? NSNumber)?.doubleValue ?? Double(hints.str("videoSize")) ?? 0
    cacheHint = (hints["cached"] as? Bool).map { $0 ? 1 : 0 } ?? -1
    label = [raw.str("name"), raw.str("title"), raw.str("description")].filter { !$0.isEmpty }
      .joined(separator: " · ")
    index = raw["fileIdx"] as? Int
    trackers = (raw["sources"] as? [String] ?? []).filter { $0.hasPrefix("tracker:") }.map {
      String($0.dropFirst(8))
    }
  }
  var selectionURL: String {
    guard !hash.isEmpty else { return address }
    let file = index.flatMap { $0 >= 0 ? String($0) : nil } ?? ""
    var url = "p2p://"+hash+"/"+file+"?"
    for tracker in trackers {
      guard let encoded = tracker.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
            url.utf8.count + encoded.utf8.count < 4090 else { continue }
      url += "tr="+encoded+"&"
    }
    return url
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
  static func platformData(_ code: String, _ type: String) async -> Data? {
    guard platforms.contains(code), ["series", "movie"].contains(type) else { return nil }
    return try? await fetch(
      "https://7a82163c306e-stremio-netflix-catalog-addon.baby-beamup.club/catalog/\(type)/\(code).json"
    )
  }
  static func platformSections(
    _ data: Data?, type: String, query: String, history: [String], genre: String = "",
    order: String = ""
  ) -> [Shelf] {
    guard let data else { return [] }
    let items = MPGCTitles(data, type)
    let filtered = MPGCFilter(items, query, nil, nil)
    let format = type == "movie" ? "Películas" : "Series"
    let list = MPGCSections(filtered, format, genre, order, Set(history)) as? [Fields] ?? []
    return list.map { Shelf(name: $0.str("name"), films: $0.list("items").compactMap(Film.init)) }
  }
  static func platform(_ code: String, type: String, query: String, history: [String]) async
    -> [Shelf]
  {
    platformSections(await platformData(code, type), type: type, query: query, history: history)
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
      return all.filter { seen.insert($0.id).inserted }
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
  struct Profile: Codable, Identifiable {
    var id: String
    var name: String
    var tint: Int
  }
  @Published var profiles = [Profile]()
  @Published var active = "main"
  var root: String { signedIn ? namespace : "guest" }
  var account: String { active == "main" ? root : root + "." + active }
  var profileName: String { profiles.first { $0.id == active }?.name ?? "Principal" }
  func loadProfiles() {
    profiles =
      (try? JSONDecoder().decode(
        [Profile].self, from: UserDefaults.standard.data(forKey: root + ".profiles") ?? Data()))
      ?? [Profile(id: "main", name: "Principal", tint: 0)]
    let saved = UserDefaults.standard.string(forKey: root + ".active")
    active = profiles.first { $0.id == saved }?.id ?? "main"
    restore()
  }
  func select(_ id: String) {
    guard profiles.contains(where: { $0.id == id }) else { return }
    active = id
    UserDefaults.standard.set(id, forKey: root + ".active")
    restore()
  }
  func saveProfile(_ name: String, _ id: String?, _ tint: Int) {
    let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !clean.isEmpty else { return }
    if let i = profiles.firstIndex(where: { $0.id == id }) {
      profiles[i].name = clean
      profiles[i].tint = tint
    } else if profiles.count < 6 {
      profiles.append(Profile(id: UUID().uuidString, name: clean, tint: tint))
    }
    UserDefaults.standard.set(try? JSONEncoder().encode(profiles), forKey: root + ".profiles")
  }
  private var remote = [String: Fields]()
  private var syncWrites: Task<Void, Never>?
  func push(_ film: Film, offset: Double? = nil, duration: Double = 0, episode: String = "") {
    guard active == "main", signedIn, let token = SessionKey.read(),
      UserDefaults.standard.bool(forKey: "writeSync")
    else { return }
    let iso = ISO8601DateFormatter().string(from: Date())
    var item =
      remote[film.id] ?? [
        "_id": film.id, "_ctime": iso, "posterShape": "poster", "year": film.year, "logo": "",
        "temp": true, "removed": true,
      ]
    item["name"] = film.name
    item["poster"] = film.poster
    item["type"] = film.type
    item["background"] = film.background
    item["_mtime"] = iso
    var state =
      item["state"] as? Fields ?? [
        "lastWatched": iso, "duration": 0, "timeWatched": 0, "timeOffset": 0,
        "overallTimeWatched": 0, "timesWatched": 0, "flaggedWatched": 0, "video_id": "",
        "watched": "", "noNotif": false,
      ]
    if let offset {
      state["lastWatched"] = iso
      state["video_id"] = episode
      state["timeOffset"] = Int(max(0, offset) * 1000)
      state["duration"] = Int(max(0, duration) * 1000)
    } else {
      item["removed"] = !films.contains(where: { $0.id == film.id })
      item["temp"] = false
    }
    item["state"] = state
    remote[film.id] = item
    let previous = syncWrites
    syncWrites = Task {
      await previous?.value
      guard token == SessionKey.read() else { return }
      let response = await Service.call(
        "datastorePut", ["authKey": token, "collection": "libraryItem", "changes": [item]])
      if response["error"] != nil || response.isEmpty {
        self.message = "Cambio guardado en el dispositivo. Error al sincronizar con Stremio."
      }
    }
  }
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
    push(film)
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
    loadProfiles()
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
    guard active == "main" else { return }
    let r = await Service.call(
      "datastoreGet", ["authKey": key, "collection": "libraryItem", "all": true, "ids": []])
    guard key == SessionKey.read(), active == "main" else { return }
    for item in r.list("result") {
      remote[item.str("_id")] = item
      guard let film = Film(item) else { continue }
      if item["removed"] as? Bool != true && !films.contains(where: { $0.id == film.id }) {
        films.append(film)
      }
      if let state = item["state"] as? Fields, let ms = state["timeOffset"] as? Double, ms > 0 {
        let video = state.str("video_id").isEmpty ? film.id : state.str("video_id")
        let last =
          ISO8601DateFormatter().date(
            from: state.str("lastWatched").replacingOccurrences(
              of: #"\.\d+Z$"#, with: "Z", options: .regularExpression))?.timeIntervalSince1970 ?? 0
        if !history.contains(where: { $0.id == film.id })
          || last > UserDefaults.standard.double(forKey: account + film.id + ".updated")
        {
          history.removeAll { $0.id == film.id }
          history.append(film)
          UserDefaults.standard.set(last, forKey: account + film.id + ".updated")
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
    remote = [:]
    loadProfiles()
  }
}

enum PhoneFile {
  static func select(paths: [String], sizes: [UInt64], specified: Int?, episode: String) -> Int? {
    guard paths.count == sizes.count else { return nil }
    let videos = paths.indices.filter { i in
      let file = paths[i].lowercased()
      return ["mp4", "m4v", "mov", "mkv", "avi", "webm", "ts", "m2ts", "mpg", "mpeg", "wmv", "flv"]
        .contains((file as NSString).pathExtension)
        && (paths.count == 1 || (!file.contains("sample.") && !file.contains("trailer.")))
    }
    if let specified, specified >= 0, videos.contains(specified) { return specified }
    let parts = episode.split(separator: ":")
    if parts.count >= 3, let season = Int(parts[parts.count - 2]), let ep = Int(parts.last!),
      videos.count > 1
    {
      let pattern = "(?i)(?:s0*\(season)[ ._-]*e0*\(ep)|(?<![0-9])0*\(season)x0*\(ep))(?![0-9])"
      return videos.first { paths[$0].range(of: pattern, options: .regularExpression) != nil }
    }
    return videos.max { sizes[$0] < sizes[$1] }
  }
}
