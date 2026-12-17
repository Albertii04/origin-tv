import CryptoKit
import Foundation

// Parse the v1 info dictionary in place. Never write .torrent files to disk, read a payload,
// reinterpret a private torrent as public, or trust the tracker URLs inside the descriptor.
struct MPDescriptor {
    let hash: String
    let name: String
    let size: Int64

    private struct Reader {
        let data: [UInt8]
        var cursor = 0
        var tokens = 0
        var current: UInt8? { cursor < data.count ? data[cursor] : nil }

        mutating func take(_ byte: UInt8) -> Bool {
            guard current == byte else { return false }
            cursor += 1
            return true
        }

        mutating func decimal() -> Int? {
            let start = cursor
            var value = 0
            while let byte = current, (48...57).contains(byte) {
                guard cursor - start < 17, cursor == start || data[start] != 48 else { return nil }
                value = value * 10 + Int(byte - 48)
                cursor += 1
            }
            return cursor == start ? nil : value
        }

        mutating func bytes() -> ArraySlice<UInt8>? {
            guard let count = decimal(), take(58), count <= data.count - cursor else { return nil }
            let start = cursor
            cursor += count
            return data[start..<cursor]
        }

        mutating func key() -> String? {
            guard let value = bytes(), value.count <= 256 else { return nil }
            return String(bytes: value, encoding: .utf8)
        }

        mutating func integer() -> Int? {
            guard take(105), let number = decimal(), take(101) else { return nil }
            return number
        }

        mutating func skip(depth: Int = 0) -> Bool {
            tokens += 1
            guard depth <= 16, tokens < 16384 else { return false }
            if current == 105 { return integer() != nil }
            let dict = take(100)
            if dict || take(108) {
                while !take(101) {
                    if dict && bytes() == nil { return false }
                    guard skip(depth: depth + 1) else { return false }
                }
                return true
            }
            return bytes() != nil
        }
    }

    init?(_ data: Data) {
        guard data.count <= MPSourceHTTP.bodyLimit else { return nil }
        var reader = Reader(data: Array(data))
        guard reader.take(100) else { return nil }
        var info: Range<Int>?
        var title = "", utf8 = ""
        var size = 0, pieceSize = 0, pieces = 0
        var seen = Set<String>()
        while !reader.take(101) {
            guard let key = reader.key() else { return nil }
            if key != "info" {
                guard reader.skip() else { return nil }
                continue
            }
            let start = reader.cursor
            guard info == nil, reader.take(100) else { return nil }
            while !reader.take(101) {
                guard let field = reader.key(), seen.insert(field).inserted else { return nil }
                switch field {
                case "name", "name.utf-8":
                    guard let raw = reader.bytes(), raw.count <= 768 else { return nil }
                    if field == "name" { title = String(decoding: raw, as: UTF8.self) }
                    else { utf8 = String(decoding: raw, as: UTF8.self) }
                case "private": guard reader.integer() == 0 else { return nil }
                case "length": size = reader.integer() ?? 0
                case "piece length": pieceSize = reader.integer() ?? 0
                case "pieces":
                    guard let raw = reader.bytes(), raw.count % 20 == 0 else { return nil }
                    pieces = raw.count / 20
                case "files", "file tree": return nil
                default: guard reader.skip() else { return nil }
                }
            }
            info = start..<reader.cursor
        }
        let file = (utf8.isEmpty ? title : utf8).sourceClean
        guard let info, reader.cursor == reader.data.count, (1...1_999_999_999_999).contains(size),
              (16384...67108864).contains(pieceSize), (size - 1) / pieceSize + 1 == pieces,
              !file.contains("/"), !file.contains("\\"), file.sourceTest(#"\.(avi|mp4|m4v|mkv|mov|webm)\z"#) else { return nil }
        // BitTorrent v1 defines its content identifier over the original bencoded byte range.
        hash = Insecure.SHA1.hash(data: Data(reader.data[info])).map { String(format:"%02x",$0) }.joined()
        name = file
        self.size = Int64(size)
    }

    func matches(_ title: MPTitle) -> Bool {
        let words = (name as NSString).deletingPathExtension.sourceKey
        return title.queries.contains { query in
            let key = query.sourceKey
            if words == key { return true }
            guard words.hasPrefix(key + " ") else { return false }
            let rest = String(words.dropFirst(key.count + 1))
            if let year = rest.sourceYear { return year == title.year }
            return rest.sourceTest(#"^(?:cast|castellano|espanol|720p?|1080p?|2160p?|4k|bluray|bdrip|dvdrip|hdrip|microhd|web|hdtv)(?: |$)"#)
        }
    }
}

extension MPChannel {
    func pasaFilms(_ title: MPTitle, _ web: MPSourceReader) async -> [MPRelease] {
        guard !title.video.series, title.year != nil else { return [] }
        for query in title.queries {
            let search = await web.document(.pasa, "/", [("s",query)])
            let cards = search.sourceMatches(#"<a href="https://pasateatorrent\.org/([a-z0-9_-]+)/"\s+x-on:mouseover=[^>]+>(.{1,4096}?)</a>"#, limit: 32)
            let paths = Set(cards.filter { card in
                let name = card[2].sourceCapture(#"<p\b[^>]{0,300}>([^<]{1,256})</p>"#)
                return card[1].sourceSlug && title.matches(name, year: title.year)
            }.map { $0[1] })
            guard paths.count == 1, let slug = paths.first else { continue }
            let detail = await web.document(.pasa, "/\(slug)/")
            guard title.matchesLabel(detail.sourceCapture(#"<h1[^>]*>([^<]{1,256})</h1>"#)) else { break }
            var links: [(URL,String,String)] = []
            for block in detail.components(separatedBy: "</tr>").prefix(36) {
                let key = block.sourceCapture(#"href="https://pasateatorrent\.org/files/torrents/peliculas/([^/"?#]{1,210}\.torrent)""#)
                guard !key.isEmpty, let file = key.sourceHTML.removingPercentEncoding,
                      !file.contains("/"), !file.contains("\\"), !file.contains("%"), file == file.sourceClean,
                      let url = MPSourceHost.pasa.url("/files/torrents/peliculas/" + file),
                      !links.contains(where: { $0.0 == url }) else { continue }
                let cells = block.sourceMatches(#"<td[^>]*>\s*([^<>]{1,44}?)\s*</td>"#, limit: 3).map { $0[1].sourceClean }
                let quality = cells.filter { $0.sourceTest(#"^(?:720p|1080p|2160p|4K|BluRay|BDRip|DVDRip|HDRip|MicroHD|WEB-DL)$"#) }.joined(separator:" ")
                let audio = block.sourceCapture(#"<img[^>]{1,360}title="([^"]{1,65})"[^>]*>\s*</td>"#)
                links.append((url,quality,audio))
            }
            return await withTaskGroup(of: MPRelease?.self, returning: [MPRelease].self) { group in
                for (url,quality,audio) in links.prefix(5) {
                    group.addTask {
                        guard !Task.isCancelled, let data = await web.read(url), let info = MPDescriptor(data),
                              info.matches(title) else { return nil }
                        let size = String(format: "%.2f GB", Double(info.size) / 1073741824)
                        let name = info.name.addingPercentEncoding(withAllowedCharacters:.alphanumerics) ?? ""
                        return MPRelease(.pasa, magnet:"magnet:?xt=urn:btih:\(info.hash)&dn=\(name)",
                                         quality:quality,audio:audio,size:size,bytes:info.size)
                    }
                }
                var found = [MPRelease]()
                for await result in group { if let result { found.append(result) } }
                return found
            }
        }
        return []
    }
}
