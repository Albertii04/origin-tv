// Native adapters for the movie and episode channels documented in docs/TV-Sources.md.
// Only typed metadata enters the player. No plugins, web views or scripts are run.
import Foundation

enum MPProvider: Int, CaseIterable, Sendable {
    case balandro = 1, alfa = 2
}

enum MPChannel: String, Sendable {
    case panda = "PelisPanda", hack = "HackTorrent", mi = "MiTorrent"
    case pelis = "PelisYSeries", yts = "YTS", pasa = "PásateATorrent"

    // Several Kodi channels publish the same catalogue. Give each a single owner.
    static func plan(_ mask: Int, episode: Bool) -> [(MPChannel, MPProvider)] {
        let b = mask & MPProvider.balandro.rawValue != 0
        let a = mask & MPProvider.alfa.rawValue != 0
        guard b || a else { return [] }
        var result: [(MPChannel, MPProvider)] = [
            (.panda, b ? .balandro : .alfa),
            (.hack, a ? .alfa : .balandro),
            (.mi, a ? .alfa : .balandro)
        ]
        if !episode {
            if b {
                result.append((.pelis, .balandro))
                result.append((.pasa, .balandro))
            }
            if a { result.append((.yts, .alfa)) }
        }
        return result
    }
}

typealias MPObject = [String: Any]

extension Dictionary where Key == String, Value == Any {
    func text(_ key: String) -> String {
        if let s = self[key] as? String { return s }
        if let n = self[key] as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() { return n.stringValue }
        return ""
    }
    func rows(_ key: String) -> [MPObject] { self[key] as? [MPObject] ?? [] }
}

extension String {
    func sourceMatches(_ expression: String, limit: Int = 1) -> [[String]] {
        guard let re = try? NSRegularExpression(pattern: expression, options: [.caseInsensitive, .dotMatchesLineSeparators]) else { return [] }
        var result = [[String]]()
        re.enumerateMatches(in: self, range: NSRange(startIndex..., in: self)) { match, _, stop in
            guard let match else { return }
            result.append((0..<match.numberOfRanges).map { i in
                guard let r = Range(match.range(at: i), in: self) else { return "" }
                return String(self[r])
            })
            if result.count >= limit { stop.pointee = true }
        }
        return result
    }

    func sourceCapture(_ pattern: String) -> String { sourceMatches(pattern).first?.dropFirst().first ?? "" }
    func sourceTest(_ pattern: String) -> Bool { range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }

    var sourceClean: String {
        String(prefix(256).unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0)
            && !CharacterSet.illegalCharacters.contains($0) && ![0x202a,0x202b,0x202c,0x202d,0x202e,0x2066,0x2067,0x2068,0x2069].contains($0.value) }
            .map(String.init).joined().trimmingCharacters(in: .whitespacesAndNewlines))
    }

    var sourceHTML: String {
        guard contains("&") else { return self }
        var s = self
        for match in sourceMatches(#"&#(x[0-9a-f]{1,6}|[0-9]{1,7});"#, limit: 32) {
            let hex = match[1].lowercased().hasPrefix("x")
            if let value = UInt32(match[1].dropFirst(hex ? 1 : 0), radix: hex ? 16 : 10),
               let char = UnicodeScalar(value), value > 31 {
                s = s.replacingOccurrences(of: match[0], with: String(char))
            }
        }
        for (escaped, raw) in [("&nbsp;"," "),("&quot;","\""),("&apos;","'"),("&ndash;","–"),("&amp;","&")] {
            s = s.replacingOccurrences(of: escaped, with: raw)
        }
        return s
    }

    var sourceFold: String {
        folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive],
                locale: Locale(identifier: "es_ES")).lowercased()
    }

    var sourceKey: String {
        sourceFold.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
    }

    var sourceYear: Int? {
        let digits = sourceCapture(#"^((?:18|19|20)[0-9]{2})(?:\D|$)"#)
        return Int(digits)
    }

    var sourceSlug: Bool {
        utf8.count <= 200 && sourceTest(#"^[a-z0-9][a-z0-9_-]*\z"#)
    }
}

struct MPVideo: Hashable, Sendable {
    let type: String
    let id: String
    let imdb: String
    let season: Int?
    let episode: Int?
    var series: Bool { episode != nil }
    var tmdbPath: String { series ? "tv" : "movie" }

    init?(_ type: String, _ id: String) {
        let parts = id.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard let root = parts.first, root.sourceTest(#"^tt[0-9]{5,12}\z"#) else { return nil }
        if type == "movie", parts.count == 1 {
            season = nil
            episode = nil
        } else if type == "series", parts.count == 3,
                  parts[1].sourceTest(#"^\d{1,4}\z"#), parts[2].sourceTest(#"^\d{1,5}\z"#),
                  let s = Int(parts[1]), let e = Int(parts[2]), s >= 0, e > 0 {
            season = s
            episode = e
        } else { return nil }
        self.type = type
        self.id = id
        imdb = root
    }
}

struct MPTitle: Sendable {
    let video: MPVideo
    var name: String
    var spanish: String
    var year: Int?
    var tmdb: Int?

    init(_ video: MPVideo, name: String = "", spanish: String = "", year: Int? = nil, tmdb: Int? = nil) {
        self.video = video
        self.name = name.sourceHTML.sourceClean
        self.spanish = spanish.sourceHTML.sourceClean
        self.year = year
        self.tmdb = tmdb.flatMap { (1...999999999).contains($0) ? $0 : nil }
    }

    var queries: [String] {
        var names: [String] = []
        for value in [spanish, name] where !value.isEmpty && value.utf8.count <= 240 {
            let key = value.sourceKey
            if !key.isEmpty && !names.contains(where: { $0.sourceKey == key }) { names.append(value) }
        }
        return names
    }

    func matches(_ text: String, year otherYear: Int?) -> Bool {
        guard let year, year == otherYear else { return false }
        let key = text.sourceHTML.sourceKey
        return !key.isEmpty && queries.contains { $0.sourceKey == key }
    }

    func matches(_ row: MPObject) -> Bool {
        let kind = row.text("type")
        guard video.series ? ["serie","anime"].contains(kind) : kind == "pelicula" else { return false }
        if let tmdb, let id = Int(row.text("tmdb_id")), id > 0 { return id == tmdb }
        let date = row.text("year").sourceYear ?? row.text("years").sourceYear
        return matches(row.text("title"), year: date) || matches(row.text("original_title"), year: date)
    }

    func matchesLabel(_ text: String) -> Bool {
        guard let label = text.sourceClean.sourceMatches(#"^(.+?)\s*\(((?:18|19|20)[0-9]{2})\)\s*$"#).first else { return false }
        return matches(label[1], year: Int(label[2]))
    }

    func matchesEpisode(_ row: MPObject) -> Bool {
        if !video.series { return row["season"] == nil && row["episode"] == nil }
        return Int(row.text("season")) == video.season && Int(row.text("episode")) == video.episode
    }
}

struct MPRelease: Sendable {
    let channel: MPChannel
    let hash: String
    let quality: String
    let language: String
    let filename: String
    let size: String
    let seeds: Int?
    let bytes: Int64?

    // Keep only a well-formed v1 identifier. Never accept redirects, credentials, web seeds
    // or a new tracker supplied by a page. The engine already provides DHT and public trackers.
    init?(_ channel: MPChannel, magnet: String, quality: String, audio: String, size: String,
          seeds: Int? = nil, bytes: Int64? = nil) {
        guard magnet.utf8.count <= 16384, magnet.lowercased().hasPrefix("magnet:?") else { return nil }
        var hash = "", file = ""
        for part in magnet.dropFirst(8).split(separator: "&").prefix(100) {
            let pair = part.split(separator: "=", maxSplits: 1)
            guard pair.count == 2, let value = String(pair[1]).removingPercentEncoding else { continue }
            if pair[0].lowercased() == "xt", value.lowercased().hasPrefix("urn:btih:") {
                let key = String(value.dropFirst(9)).lowercased()
                guard key.sourceTest(#"^[0-9a-f]{40}\z"#), hash.isEmpty || hash == key else { return nil }
                hash = key
            } else if pair[0].lowercased() == "dn" { file = value.sourceClean }
        }
        guard !hash.isEmpty, hash != String(repeating: "0", count: 40) else { return nil }
        let label = quality.sourceClean
        let folded = (label + " " + file).sourceFold
        guard !folded.sourceTest(#"\.(?:exe|iso|zip|rar|7z|dmg|apk|msi|lnk|bat|scr|txt|pdf|html?)$"#) else { return nil }
        var quality = String(label.prefix(55))
        quality = quality.replacingOccurrences(of: #"(?i)\b(?:4k(?: ultra hd)?|uhd|full hd|hd)\b"#,
                                               with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        if quality.isEmpty && !folded.contains("4k") { quality = String(label.prefix(55)) }
        let resolution = folded.sourceCapture(#"(?<![0-9])(2160|1080|720|576|480)p?"#)
        let pixels = !resolution.isEmpty ? resolution + "p" : folded.contains("4k") ? "2160p" : ""
        let extra = !pixels.isEmpty && !quality.lowercased().contains(pixels) ? pixels : ""
        self.quality = [extra,quality].filter { !$0.isEmpty }.joined(separator: " ")
        self.channel = channel
        self.hash = hash
        self.size = size.sourceClean.sourceCapture(#"^([0-9]{1,6}(?:[.,][0-9]{1,3})?\s*[KMGT]i?B)$"#)
        self.bytes = bytes.flatMap { $0 > 0 && $0 < 2_000_000_000_000 ? $0 : nil }
        self.seeds = seeds.flatMap { (0...10_000_000).contains($0) ? $0 : nil }
        let hints = (audio.sourceClean + " " + file).sourceFold
        let tracks = hints.components(separatedBy: "subs").first?.components(separatedBy: "subtit").first ?? hints
        var tags: [String] = []
        if tracks.contains("castellano") || tracks.contains("es-es") { tags.append("Castellano") }
        else if tracks.contains("latino") || tracks.contains("latam") || tracks.contains("dual-lat") { tags.append("Latino") }
        else if tracks.contains("espanol") || tracks.contains("spanish") { tags.append("Español SPA") }
        if tracks.contains("ingles") || tracks.contains("english") || tracks.sourceTest(#"\beng\b"#) { tags.append("Inglés ENG") }
        if tracks.contains("frances") || tracks.contains("french") { tags.append("Francés FRA") }
        if tracks.contains("italiano") || tracks.contains("italian") { tags.append("Italiano ITA") }
        if tracks.contains("aleman") || tracks.contains("german") { tags.append("Alemán DEU") }
        if tracks.contains("japones") || tracks.contains("japanese") { tags.append("Japonés JPN") }
        if tracks.contains("portugues") { tags.append("Portugués POR") }
        if tracks.contains("korean") || tracks.contains("coreano") { tags.append("Coreano KOR") }
        if hints.contains("vose") || hints.contains("subtitulada") { tags.append("VOSE") }
        language = tags.joined(separator: " · ")
        filename = file
    }

    var weight: Int {
        (language.contains("Castellano") ? 100 : 0) + (language.contains("ENG") ? 40 : 0)
          + (language.isEmpty ? 0 : 20) + (quality.isEmpty ? 0 : 10) + (size.isEmpty ? 0 : 5)
          + (filename.isEmpty ? 0 : 2) + (bytes == nil ? 0 : 1)
    }

    var stream: MPObject {
        var facts = [language,size].filter { !$0.isEmpty }
        if let seeds { facts.append("👤 \(seeds)") }
        var hints: MPObject = [:]
        if let bytes { hints["videoSize"] = bytes }
        if !filename.isEmpty { hints["filename"] = filename }
        return ["name": [channel.rawValue,quality].filter { !$0.isEmpty }.joined(separator: " · "),
                "title": facts.joined(separator: " · "), "infoHash": hash, "behaviorHints": hints]
    }
}
