import Foundation

@main struct PhoneTests {
    static func main() async {
        let local = Choice(["name":"Castellano 1080p", "url":"https://example.org/movie.mp4"])!
        let english = Choice(["name":"English 4K", "infoHash":String(repeating:"0",count:40)])!
        assert(local.selectionURL == local.address)
        assert(english.selectionURL == "p2p://" + english.hash + "/?")
        assert(Choice(["externalUrl":"https://example.org"]) == nil)
        assert(Choice(["infoHash":"bad"]) == nil)
        assert(Film(["_id":"tt1", "name":"Test"])?.id=="tt1")
        let files = ["trailer.mp4", "Serie.S01E02.mkv", "Serie.S01E03.mkv"]
        func select(_ episode: String, _ index: Int? = nil) -> Int? {
            PhoneFile.select(paths: files, sizes: [999, 12, 23], specified: index, episode: episode)
        }
        assert(select("tt12:1:2") == 1)
        assert(select("tt12:1:3", -1) == 2)
        assert(select("tt12:1:4") == nil)
        assert(select("tt12") == 2)
        assert(select("tt12", 1) == 1)
        assert(PhoneFile.select(paths: ["about.txt"], sizes: [23], specified: 0, episode: "") == nil)
        assert(Service.platforms.count == Service.names.count)
        let data = Data(#"{"metas":[{"id":"tt1","type":"movie","name":"Una película","genres":["Drama"]}]}"#.utf8)
        let movies = MPGCTitles(data,"movie")
        let result=MPGCSections(MPGCFilter(movies,"pelicula",nil,nil),"Películas",nil,nil,Set<String>()) as? [Fields]
        assert(result?.first?.list("items").compactMap(Film.init).first?.name == "Una película")
        print("Phone model and shared catalogue tests OK")
        if CommandLine.arguments.contains("--online") {
            for code in Service.platforms {
                let rows = await Service.platform(code,type:"movie",query:"",history:[])
                print(code,rows.count,rows.first?.films.count ?? 0)
            }
            for group in ["Popular","Novedades","Anime"] {
                let movies=await Service.catalog("movie",group)
                print(group,movies.count, movies.first?.name ?? "-")
            }
        }
    }
}
