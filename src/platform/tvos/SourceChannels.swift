import Foundation

extension MPChannel {
    func releases(for title: MPTitle, owner: MPProvider, using web: MPSourceReader) async -> [MPRelease] {
        guard !Task.isCancelled else { return [] }
        switch self {
        case .panda, .hack: return await wpReact(title, web)
        case .mi: return await miTorrent(title, owner, web)
        case .pelis: return await pelisYSeries(title, web)
        case .pasa: return await pasaFilms(title, web)
        case .yts: return await ytsMovies(title, web)
        }
    }

    private func wpReact(_ title: MPTitle, _ web: MPSourceReader) async -> [MPRelease] {
        let host: MPSourceHost = self == .panda ? .panda : .hack
        let base = "/wp-json/wpreact/v1/"
        for query in title.queries {
            let hits = await web.object(host, base + "search", [("query",query),("posts_per_page","20"),("page","1")])
            guard !Task.isCancelled else { break }
            let rows = hits.rows("results").prefix(40).filter { $0.text("slug").sourceSlug && title.matches($0) }
            guard rows.count == 1, let row = rows.first else { continue }
            let slug = row.text("slug")
            let path = title.video.series ? "\(row.text("type"))/\(slug)/related/" : "movie/\(slug)"
            let page = await web.object(host, base + path)
            // An episode endpoint returns downloads and related items for a whole show.
            // Never recurse into "related" or accept a pack in place of an exact episode.
            guard title.video.series || (title.matches(page) && page.text("slug") == slug) else { break }
            return page.rows("downloads").prefix(3000).compactMap { row -> MPRelease? in
                guard title.matchesEpisode(row) else { return nil }
                return MPRelease(self, magnet: row.text("download_link"), quality: row.text("quality"),
                                 audio: row.text("language"), size: row.text("size"))
            }
        }
        return []
    }

    private func miTorrent(_ title: MPTitle, _ owner: MPProvider, _ web: MPSourceReader) async -> [MPRelease] {
        let path = title.video.series ? "series" : "peliculas"
        for query in title.queries {
            let page = owner == .alfa
                ? await web.document(.mi, "/search-result/", [("search_query",query),("calidad",""),("genero",""),("dtyear",""),("audio","")])
                : await web.document(.mi, "/", [("s",query)])
            let links = page.sourceMatches(#"<a\s+href=["']https://mitorrent\.mx/(peliculas|series)/([a-z0-9_-]+)/["'][^>]{0,160}>([^<]{1,256})</a>"#, limit: 50)
            let matches = Set(links.filter { $0[1] == path && $0[2].sourceSlug && title.matchesLabel($0[3]) }.map { $0[2] })
            guard matches.count == 1, let slug = matches.first else { continue }
            let detail = await web.document(.mi, "/\(path)/\(slug)/")
            guard title.matchesLabel(detail.sourceCapture(#"<h1[^>]*>([^<]{1,256})"#)) else { break }
            return Self.parseMi(detail, title.video)
        }
        return []
    }

    static func parseMi(_ html: String, _ video: MPVideo) -> [MPRelease] {
        if let season = video.season, let episode = video.episode {
            let rows = html.sourceMatches(#"<span[^>]{0,80}>\s*([0-9]+)x([0-9]+)\s*</span>\s*<span[^>]*>([^<]{0,90})</span>\s*<span[^>]*>([^<]{0,90})</span>\s*<span[^>]*>([^<]{0,96})</span>(?:\s*<span[^>]*>[^<]{0,60}</span>)?\s*<a[^>]{0,100}href=["'](magnet:[^"']+)["']"#, limit: 1500)
            return rows.compactMap { row -> MPRelease? in
                guard Int(row[1]) == season, Int(row[2]) == episode else { return nil }
                return MPRelease(.mi, magnet: row[6].sourceHTML, quality: row[4], audio: row[3], size: row[5])
            }
        }
        var found: [MPRelease] = []
        for modal in html.components(separatedBy: "downloadModal(").dropFirst().prefix(32) {
            let lang = modal.sourceCapture(#"^[^\p{L}]{1,4}([\p{L}/ :_-]{1,65})"#)
            for block in modal.components(separatedBy: "id=\"modal-quality-").dropFirst().prefix(16) {
                guard let match = block.sourceMatches(#"^([^"]{1,60})"[^<]*<span>[^<]*</span></div>\s*<p[^>]*>[^<]*</p>\s*<p[^>]*>([^<]*)</p>\s*<a[^>]{0,120}href=["'](magnet:[^"']+)["']"#).first else { continue }
                if let release = MPRelease(.mi, magnet: match[3].sourceHTML, quality: match[1], audio: lang, size: match[2]) {
                    found.append(release)
                }
            }
        }
        return found
    }

    struct Link: Sendable {
        let slug: String
        let quality: String
        let audio: String
        let size: String
    }

    static func filmLinks(_ detail: String) -> [Link] {
        guard let table = detail.range(of: #"id=['"]torrent['"]"#, options: .regularExpression) else { return [] }
        let section = detail[table.upperBound...].prefix(96_000)
        let text = String(section.prefix(upTo: section.range(of: "</table>")?.lowerBound ?? section.endIndex))
        let rows = text.sourceMatches(#"href=['"]https://www2\.pelisyseries\.net/enlaces/([a-z0-9_-]+)/['"][^>]*>\s*Obtener torrent\s*</a>\s*</td>\s*<td>\s*<strong[^>]*>([^<]*)</strong>\s*</td>\s*<td>([^<]*)</td>\s*<td>([^<]*)</td>"#, limit: 30)
        var seen = Set<String>()
        return rows.compactMap { row in
            guard row[1].sourceSlug, seen.insert(row[1]).inserted else { return nil }
            return Link(slug: row[1], quality: row[2].sourceHTML, audio: row[3].sourceHTML, size: row[4])
        }
    }

    private func pelisYSeries(_ title: MPTitle, _ web: MPSourceReader) async -> [MPRelease] {
        guard !title.video.series else { return [] }
        for query in title.queries {
            let page = await web.document(.pelis, "/", [("s",query)])
            let links = page.sourceMatches(#"<a\s+href=["']https://www2\.pelisyseries\.net/peliculas/([a-z0-9_-]+)/["'][^>]{0,120}>([^<]{1,256})</a>"#, limit: 50)
            let matches = Set(links.filter { $0[1].sourceSlug && title.matchesLabel($0[2]) }.map { $0[1] })
            guard matches.count == 1, let slug = matches.first else { continue }
            let detail = await web.document(.pelis, "/peliculas/\(slug)/")
            guard title.matchesLabel(detail.sourceCapture(#"<h1[^>]*>\s*(?:Descargar )?([^<]{1,256}?)\s+Torrent\s*</h1>"#)) else { break }
            let rows = Self.filmLinks(detail)
            return await withTaskGroup(of: MPRelease?.self, returning: [MPRelease].self) { group in
                for row in rows.prefix(12) {
                    group.addTask {
                        let html = await web.document(.pelis, "/enlaces/\(row.slug)/")
                        guard title.matchesLabel(html.sourceCapture(#"<title>([^<]{1,256})</title>"#)) else { return nil }
                        let link = html.sourceCapture(#"<a[^>]{0,80}id=['"]link['"][^>]{0,120}href=['"](magnet:[^'"]+)['"]"#)
                        return MPRelease(.pelis, magnet: link.sourceHTML, quality: row.quality, audio: row.audio, size: row.size)
                    }
                }
                var found = [MPRelease]()
                for await result in group { if let result { found.append(result) } }
                return found
            }
        }
        return []
    }

    // Alfa's YTS channel, using the catalogue's exact IMDb lookup rather than a free-text match.
    private func ytsMovies(_ title: MPTitle, _ web: MPSourceReader) async -> [MPRelease] {
        guard !title.video.series else { return [] }
        let json = await web.object(.yts, "/api/v2/movie_details.json", [("imdb_id",title.video.imdb)])
        guard json.text("status") == "ok", let data = json["data"] as? MPObject,
              let movie = data["movie"] as? MPObject, movie.text("imdb_code") == title.video.imdb else { return [] }
        let languages = ["en":"English","es":"Español","it":"Italian","fr":"French","pt":"Portuguese",
                         "de":"German","ja":"Japanese","ko":"Korean"]
        return movie.rows("torrents").prefix(40).compactMap { row in
            let tags = [row.text("quality"),row.text("type"),row.text("video_codec")].filter { !$0.isEmpty }
            return MPRelease(.yts, magnet: "magnet:?xt=urn:btih:" + row.text("hash"), quality: tags.joined(separator: " "),
                             audio: languages[movie.text("language")] ?? "", size: row.text("size"),
                             seeds: Int(row.text("seeds")), bytes: Int64(row.text("size_bytes")))
        }
    }
}
