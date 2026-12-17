// Offline catalogue and lifecycle regression tests. No network, accounts, trackers or real hashes.
import Foundation

private let first = String(repeating: "1", count: 40)
private let second = String(repeating: "2", count: 40)
private let third = String(repeating: "3", count: 40)
private let movie = MPVideo("movie","tt1000001")!
private let seed = MPTitle(movie, name: "The Test", spanish: "La prueba", year: 2003, tmdb: 355)
private func bytes(_ object: MPObject) -> Data { try! JSONSerialization.data(withJSONObject: object) }
private func html(_ value: String) -> Data { Data(value.utf8) }
private func magnet(_ value: String) -> String { "magnet:?xt=urn:btih:" + value }

private actor TestWeb: MPSourceReader {
    private var calls = [URL]()
    let slow: Bool
    let empty: Bool
    init(slow: Bool = false, empty: Bool = false) { self.slow = slow; self.empty = empty }

    func count(_ host: MPSourceHost, _ path: String) -> Int {
        calls.filter { $0.host == host.rawValue && $0.path.hasPrefix(path) }.count
    }

    func read(_ url: URL) async -> Data? {
        precondition(MPSourceHost.accepts(url))
        calls.append(url)
        if empty { return nil }
        switch MPSourceHost(rawValue: url.host!)! {
        case .meta:
            return bytes(["meta":["type":"movie","id":movie.id,"name":"The Test","year":"2003","moviedb_id":355]])
        case .tmdb: return html("<title>La prueba (2003) — The Movie Database (TMDB)</title>")
        case .panda,.hack:
            if slow && url.host == MPSourceHost.hack.rawValue {
                try? await Task.sleep(nanoseconds: 50_000_000_000)
                return nil
            }
            var item: MPObject = ["type":"pelicula","slug":"la-prueba","title":"La prueba","year":"2003","tmdb_id":"355"]
            if url.path.hasSuffix("/search") {
                precondition(URLComponents(url:url,resolvingAgainstBaseURL:false)?.queryItems?.first?.value == "La prueba")
                return bytes(["results":[["type":"serie","slug":"other","year":"2003","tmdb_id":355],
                    ["type":"pelicula","slug":"wrong","title":"La prueba","year":"2003","tmdb_id":"412"],item]])
            }
            precondition(url.path.hasSuffix("/movie/la-prueba"))
            let label = url.host == MPSourceHost.panda.rawValue ? "Castellano/Inglés" : "Castellano"
            item["downloads"] = [["quality":"WEB-DL 1080p","download_link":magnet(first),"language":label,"size":"3.4 GB"],
                                 ["quality":"4K","download_link":"https://external.invalid/","language":"Castellano"]]
            item["related"] = [["download_link":magnet(third)]]
            return bytes(item)
        case .mi, .pasa: return html("<html><title>Nothing here</title></html>")
        case .pelis:
            if url.path == "/" {
                return html("""
                <a href="https://www2.pelisyseries.net/peliculas/older/">La prueba (1967)</a>
                <a href="https://www2.pelisyseries.net/peliculas/la-prueba/">La prueba (2003)</a>
                """)
            }
            if url.path.contains("/peliculas/") {
                precondition(url.path.contains("la-prueba"))
                let row = "<tr><td><a href='https://www2.pelisyseries.net/enlaces/abc/'>Obtener torrent</a></td><td><strong class='quality'>HD 720p</strong></td><td>VOSE</td><td>2 GB</td></tr>"
                return html("<h1>Descargar La prueba (2003) Torrent</h1><div id='torrent'><table>" + row + row + "</table></div>")
            }
            return html("<title>La prueba (2003)</title><a id='link' href='\(magnet(second))'>link</a>")
        case .yts:
            return bytes(["status":"ok","data":["movie":["imdb_code":movie.id,"language":"en",
                "torrents":[["hash":third,"quality":"720p","size_bytes":1643400000,"seeds":21]]]]])
        }
    }
}

@main private struct SourceTests {
    static func main() async {
        descriptors()
        precondition(MPVideo("movie","tt1000001:1:2") == nil)
        precondition(MPVideo("movie","tt1000001/..") == nil)
        precondition(MPVideo("tv","tt1000001") == nil)
        precondition(MPVideo("series","tt1000001") == nil)
        precondition(MPVideo("series","tt1000001:1:0") == nil)
        let tv = MPVideo("series","tt1000001:2:7")!
        let show = MPTitle(tv, name:"Episode",year:2022)
        precondition(show.matchesEpisode(["season":2,"episode":"7"]))
        precondition(!show.matchesEpisode(["season":"1","episode":"7"]))
        precondition(!show.matchesEpisode(["season":2,"episode":"07-08"]))
        precondition(!show.matchesEpisode([:]))
        precondition(!seed.matchesLabel("La prueba (1993)"))
        precondition(!seed.matchesLabel("La prueba II (2003)"))
        precondition(seed.matchesLabel("La PRUÉBA (2003)"))
        precondition(seed.matchesLabel("The Test (2003)"))
        precondition(!seed.matches(["type":"pelicula","title":"La prueba","year":2003,"tmdb_id":"99"]))
        precondition(!"../../oops".sourceSlug && !"a?b".sourceSlug)
        precondition("Ma&#241;ana &amp; t&#xfa;".sourceHTML == "Mañana & tú")
        for bad in ["noscheme","http://pelispanda.org/","https://127.0.0.1/","https://pelispanda.org@external.invalid/",
                    "https://pelispanda.org:8090/","https://user:pass@pelispanda.org/","https://pelispanda.org.external.invalid/"] {
            precondition(!MPSourceHost.accepts(URL(string:bad)!))
        }
        let query = MPSourceHost.mi.url("/", [("s","A + B & C")])!
        precondition(query.absoluteString.contains("%2B") && query.absoluteString.contains("%26"))
        for bad in [magnet("123"),magnet(first+"F"),magnet(String(repeating:"0",count:40)),magnet(first)+"&xt=urn:btih:"+second,
                    magnet(first)+"&dn=bad.exe","javascript:void(0)","https://example.invalid/video",""] {
            precondition(MPRelease(.mi, magnet:bad,quality:"",audio:"",size:"") == nil)
        }
        let dual = MPRelease(.panda,magnet:magnet(first)+"&dn=Sample.2160p.Ingles&tr=http://127.0.0.1:12&ws=http://example.invalid/",
                             quality:"4K",audio:"Castellano",size:"2.4 GB")!
        precondition(!String(describing:dual.stream).contains("127.0.0.1"))
        precondition(dual.language.contains("Castellano") && dual.language.contains("Inglés"))
        let a = "<span> 2x7 </span><span> Latino/Inglés </span><span> WEB-DL 1080p </span><span> 2.68 GB                            </span><span> Subtítulos: Sí </span><a href=\"\(magnet(second))\">"
        let mi = MPChannel.parseMi(a.replacingOccurrences(of:"2x7",with:"2x8")+a, tv)
        precondition(mi.count == 1 && mi.first?.size == "2.68 GB")
        precondition(MPChannel.plan(0,episode:false).isEmpty)
        let web = TestWeb()
        let batch = await MPSourceBatch.find(MPTitle(movie), mask:3, using:web)
        precondition(batch.received == 4 && batch.count == 3 && !batch.timedOut)
        let b = batch.streams[.balandro] ?? "", al = batch.streams[.alfa] ?? ""
        precondition(b.contains(first) && b.contains(second) && b.contains("VOSE") && b.contains("Castellano"))
        precondition(al.contains(third) && !al.contains(first) && !al.contains(second))
        let count = await web.count(.pelis,"/enlaces")
        precondition(count == 1)
        let quick = await MPSourceBatch.find(seed, mask:3, using:TestWeb(slow:true),budget:300_000_000)
        precondition(quick.timedOut && quick.count == 3)
        for mask in [1,2] {
            let only = await MPSourceBatch.find(seed, mask:mask, using:TestWeb())
            precondition(only.streams.count == 1 && only.streams[MPProvider(rawValue:mask)!] != nil)
        }
        await lifecycle()
        print("Native source adapters passed: identity, languages, episodes, deduplication, timeout, cache and isolation")
    }
    static func descriptors() {
        func torrent(_ name: String, extra: String = "") -> Data {
            html("d4:infod6:lengthi131072e4:name\(name.utf8.count):\(name)12:piece lengthi131072e6:pieces20:12345678901234567890\(extra)ee")
        }
        let valid = torrent("La prueba (2003).mkv")
        let film = MPDescriptor(valid)!
        precondition(film.matches(seed) && film.hash.count == 40 && film.size == 131072)
        precondition(!MPDescriptor(torrent("La prueba (1991).mkv"))!.matches(seed))
        precondition(!MPDescriptor(torrent("La prueba 2.mp4"))!.matches(seed))
        precondition(!MPDescriptor(torrent("Otra película.mkv"))!.matches(seed))
        precondition(MPDescriptor(torrent("Sample.mkv",extra:"7:privatei1e")) == nil)
        precondition(MPDescriptor(torrent("Sample.mkv",extra:"4:name1:x")) == nil)
        precondition(MPDescriptor(torrent("Sample.mkv",extra:"5:filesle")) == nil)
        precondition(MPDescriptor(torrent("Sample.rar")) == nil)
        precondition(MPDescriptor(torrent("../Sample.mp4")) == nil)
        precondition(MPDescriptor(html("d4:info99999999999999999999999:")) == nil)
        for i in 0..<valid.count { precondition(MPDescriptor(Data(valid.prefix(i))) == nil) }
    }

    @MainActor static func lifecycle() async {
        final class Clock { var time = 0.0 }
        let clock = Clock()
        let web = TestWeb()
        let cache = MPSourceLookup(web:web,now:{ clock.time })
        let initial = MPSourceLookup.Scope(account:21,profile:7,mask:3)
        func get(_ scope: MPSourceLookup.Scope) async -> Int {
            await withCheckedContinuation { more in
                cache.start(seed,scope:scope) { more.resume(returning:$0.count) }
            }
        }
        cache.start(seed,scope:initial)
        cache.start(seed,scope:initial)
        cache.leave()
        let result = await get(initial)
        precondition(result == 3)
        var inline = true
        var hit = false
        cache.start(seed,scope:initial) { batch in
            precondition(!inline && batch.count == 3)
            hit = true
        }
        inline = false
        let again = await get(initial)
        let one = await web.count(.panda, "/wp-json/wpreact/v1/search")
        precondition(hit && again == 3 && one == 1)
        clock.time += 241
        _ = await get(initial)
        _ = await get(.init(account:21,profile:8,mask:3))
        _ = await get(.init(account:22,profile:8,mask:3))
        _ = await get(.init(account:22,profile:8,mask:1))
        let total = await web.count(.panda,"/wp-json/wpreact/v1/search")
        precondition(total == 5)
        let slowCache = MPSourceLookup(web:TestWeb(slow:true))
        let cancelled: Int = await withCheckedContinuation { more in
            slowCache.start(seed,scope:initial) { more.resume(returning:$0.count) }
            slowCache.start(seed,scope:.init(account:22,profile:8,mask:0))
        }
        precondition(cancelled == 0)
    }
}
