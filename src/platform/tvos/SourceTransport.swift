import Foundation

// Requests are generated from catalogue identifiers, never from a link to an arbitrary host.
enum MPSourceHost: String, CaseIterable, Sendable {
    case panda = "pelispanda.org", hack = "hacktorrent.cc", mi = "mitorrent.mx"
    case pelis = "www2.pelisyseries.net", yts = "movies-api.accel.li"
    case pasa = "pasateatorrent.org"
    case tmdb = "www.themoviedb.org", meta = "v3-cinemeta.strem.io"

    func url(_ path: String, _ query: [(String,String)] = []) -> URL? {
        var parts = URLComponents()
        parts.scheme = "https"
        parts.host = rawValue
        parts.path = path
        if !query.isEmpty {
            parts.queryItems = query.map { URLQueryItem(name: $0.0, value: $0.1) }
            parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        }
        guard let url = parts.url, Self.accepts(url) else { return nil }
        return url
    }

    static func accepts(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host, Self(rawValue: host) != nil,
              url.port == nil, url.user == nil, url.password == nil, url.fragment == nil,
              url.absoluteString.utf8.count <= 1400 else { return false }
        return true
    }
}

protocol MPSourceReader: Sendable {
    func read(_ url: URL) async -> Data?
}

extension MPSourceReader {
    func document(_ host: MPSourceHost, _ path: String, _ query: [(String,String)] = []) async -> String {
        guard !Task.isCancelled, let url = host.url(path, query), let body = await read(url) else { return "" }
        return String(decoding: body, as: UTF8.self)
    }

    func object(_ host: MPSourceHost, _ path: String, _ query: [(String,String)] = []) async -> MPObject {
        guard !Task.isCancelled, let url = host.url(path, query), let body = await read(url),
              !Task.isCancelled, let json = try? JSONSerialization.jsonObject(with: body) as? MPObject else { return [:] }
        return json
    }
}

final class MPSourceHTTP: NSObject, URLSessionTaskDelegate, MPSourceReader {
    static let shared = MPSourceHTTP()
    static let bodyLimit = 1_500_000
    private let session: URLSession

    override init() {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForRequest = 3.5
        config.timeoutIntervalForResource = 5
        config.httpMaximumConnectionsPerHost = 3
        config.httpAdditionalHeaders = ["User-Agent": "MPGC.TV/4.12 (Apple TV; tvOS)",
                                        "Accept": "application/json, text/html,*/*"]
        session = URLSession(configuration: config)
        super.init()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        guard let next = request.url, MPSourceHost.accepts(next), next.host == task.originalRequest?.url?.host else {
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }

    func read(_ url: URL) async -> Data? {
        guard !Task.isCancelled, MPSourceHost.accepts(url) else { return nil }
        do {
            let (stream,response) = try await session.bytes(for: URLRequest(url: url), delegate: self)
            defer { stream.task.cancel() }
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  response.expectedContentLength <= Self.bodyLimit,
                  let final = response.url, final.host == url.host, MPSourceHost.accepts(final),
                  let mime = response.mimeType?.lowercased() else { return nil }
            if url.pathExtension.lowercased() == "torrent" {
                guard url.host == MPSourceHost.pasa.rawValue, url.path.hasPrefix("/files/torrents/peliculas/"),
                      ["application/x-bittorrent","application/octet-stream"].contains(mime) else { return nil }
            } else if !["text/html","application/json","text/plain","application/xhtml+xml"].contains(mime) {
                return nil
            }
            var buffer = [UInt8]()
            buffer.reserveCapacity(min(200_000, max(4096, Int(response.expectedContentLength))))
            for try await byte in stream {
                if buffer.count >= Self.bodyLimit || (buffer.count & 4095 == 0 && Task.isCancelled) { return nil }
                buffer.append(byte)
            }
            return Task.isCancelled ? nil : Data(buffer)
        } catch { return nil }
    }
}

extension MPTitle {
    // When Play comes straight from Continue Watching the detail screen may never have been entered.
    func localized(using web: MPSourceReader) async -> MPTitle {
        var result = self
        if name.isEmpty || year == nil || (tmdb == nil && spanish.isEmpty) {
            let data = await web.object(.meta, "/meta/\(video.type)/\(video.imdb).json")
            if let m = data["meta"] as? MPObject, m.text("id") == video.imdb, m.text("type") == video.type {
                if !m.text("name").isEmpty { result.name = m.text("name").sourceHTML.sourceClean }
                result.year = m.text("year").sourceYear ?? m.text("releaseInfo").sourceYear ?? year
                result.tmdb = Int(m.text("moviedb_id")) ?? tmdb
            }
        }
        if result.spanish.isEmpty, let id = result.tmdb, (1...999999999).contains(id) {
            let html = await web.document(.tmdb, "/\(video.tmdbPath)/\(id)", [("language","es-ES")])
            if let label = html.sourceMatches(#"<title>\s*([^<>]{1,250}?)\s*\(((?:18|19|20)[0-9]{2})(?:\s*[-–—]\s*[0-9]{0,4})?\)\s*[-–—]"#).first,
               let date = Int(label[2]), result.year == nil || result.year == date {
                result.spanish = label[1].sourceHTML.sourceClean
                result.year = date
            }
        }
        return result
    }
}
