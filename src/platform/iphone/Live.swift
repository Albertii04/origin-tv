import SwiftUI

struct Station: Identifiable {
  let name: String, key: String, links: [URL], ids: [String]
  var id: String { key }
  init(_ raw: Fields) {
    name = raw.str("name")
    key = raw.str("key").isEmpty ? raw.str("id") : raw.str("key")
    links = raw["sources"] as? [URL] ?? []
    ids = raw["aceIDs"] as? [String] ?? []
  }
  func play(_ index: Int? = nil) -> Playback {
    let options = links.enumerated().compactMap { i, u in
      index == nil || index == i ? Choice(["url": u.absoluteString]) : nil
    }
    let channels = ids.enumerated().compactMap { i, k in index == nil || index == i ? k : nil }
    return Playback(name: name, choices: options, channels: channels)
  }
}
struct StationRow: Identifiable {
  let id: String
  let items: [Station]
}
struct Live: View {
  @State private var rows = [StationRow]()
  @State private var publicRows = [StationRow]()
  @State private var current = [EventTile]()
  @State private var fixtures = [EventRow]()
  @State private var info = ""
  @State private var matching = false
  @AppStorage("savedChannels") private var saved = ""
  @State private var favoritesOnly = false
  var channelRows: [StationRow] {
    if !favoritesOnly { return sport ? rows : publicRows }
    let favorites = Set(saved.split(separator: "|").map(String.init))
    return [
      StationRow(
        id: "Mis canales",
        items: (rows + publicRows).flatMap(\.items).filter { favorites.contains($0.id) })
    ]
  }
  func openEvent(_ tile: EventTile) async {
    guard !matching else { return }
    if tile.start > Date() {
      info = tile.name + " · " + tile.start.formatted(date: .abbreviated, time: .shortened)
      return
    }
    if !tile.station.ids.isEmpty || !tile.station.links.isEmpty {
      watch = tile.station.play()
      return
    }
    matching = true
    defer { matching = false }
    let slug =
      tile.league == "Copa del Rey"
      ? "copa-del-rey" : tile.league == "Champions" ? "liga-campeones" : "la-liga"
    let path = "https://www.futbolenlatv.es/competicion/" + slug
    guard let data = try? await Service.fetch(path) else {
      info = "No se ha podido consultar el canal de este partido."
      return
    }
    let keys =
      MPGCMatchChannels(
        ["name": tile.name, "fixture": tile.league, "start": tile.start],
        String(decoding: data, as: UTF8.self)) as? [String] ?? []
    let ids = rows.flatMap(\.items).filter { keys.contains($0.key) }.flatMap(\.ids)
    guard !ids.isEmpty else {
      info = "No hay un canal confirmado para este partido."
      return
    }
    watch = Playback(name: tile.name, channels: ids)
  }
  @ViewBuilder func events(_ title: String, _ tiles: [EventTile]) -> some View {
    let list = tiles.filter {
      query.isEmpty || $0.name.localizedCaseInsensitiveContains(query)
        || $0.league.localizedCaseInsensitiveContains(query)
    }
    if !list.isEmpty {
      Text(title).font(.headline)
      ScrollView(.horizontal) {
        LazyHStack(spacing: 12) {
          ForEach(list) { item in
            Button {
              Task { await openEvent(item) }
            } label: {
              VStack(alignment: .leading, spacing: 9) {
                HStack {
                  Text(item.league).font(.caption.bold()).lineLimit(1)
                  Spacer()
                  if item.confirmed {
                    Label("Directo", systemImage: "dot.radiowaves.left.and.right").foregroundStyle(
                      .mint)
                  } else {
                    Text(item.start.formatted(date: .abbreviated, time: .shortened))
                  }
                }.font(.caption)
                if !item.home.isEmpty || !item.away.isEmpty {
                  HStack(spacing: 25) {
                    ForEach([item.home, item.away], id: \.self) { url in
                      SportsMark(address: url, fallback: "").frame(width: 44, height: 44)
                    }
                  }.frame(maxWidth: .infinity)
                }
                Text(item.name).font(.headline).lineLimit(2).multilineTextAlignment(.leading)
              }.padding().frame(width: 285, height: 155, alignment: .leading)
                .background(
                  LinearGradient(
                    colors: [.indigo, .blue.opacity(0.35)], startPoint: .topLeading,
                    endPoint: .bottomTrailing), in: .rect(cornerRadius: 18))
            }.buttonStyle(.plain)
          }
        }
      }.scrollIndicators(.hidden)
    }
  }
  @State private var watch: Playback?
  @State private var query = ""
  @State private var sport = true
  @State private var busy = false
  var body: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 18) {
        Picker("Sección", selection: $sport) {
          Text("Deportes").tag(true)
          Text("Canales").tag(false)
        }.pickerStyle(.segmented)
        if busy { ProgressView().frame(maxWidth: .infinity) }
        if !busy && rows.isEmpty && sport {
          Text("No hay listas deportivas disponibles. Desliza para actualizar.")
        }
        if matching { ProgressView("Comprobando canal…") }
        if sport && !favoritesOnly { events("Ahora en deportes", current) }
        ForEach(channelRows) { group in
          let matches = group.items.filter {
            query.isEmpty || $0.name.localizedCaseInsensitiveContains(query)
          }
          if !matches.isEmpty {
            Text(group.id).font(.headline)
            ScrollView(.horizontal) {
              LazyHStack(spacing: 12) {
                ForEach(matches) { channel in
                  Button {
                    watch = channel.play()
                  } label: {
                    Group {
                      if ChannelArt.supports(channel.key) {
                        ChannelArt(key: channel.key, name: channel.name)
                      } else {
                        ZStack {
                          LinearGradient(
                            colors: [.indigo.opacity(0.35), .teal.opacity(0.4)],
                            startPoint: .topLeading, endPoint: .bottomTrailing)
                          SportsMark(
                            address: ChannelLogo(key: channel.key).url, fallback: channel.name
                          )
                          .frame(width: 144, height: 68)
                        }
                      }
                    }.frame(width: 215, height: 96).clipShape(.rect(cornerRadius: 13))
                  }.buttonStyle(.plain).accessibilityLabel(channel.name)
                    .contextMenu {
                      let isSaved = saved.split(separator: "|").contains(Substring(channel.id))
                      Button(isSaved ? "Quitar de mis canales" : "Guardar en mis canales") {
                        var ids = Set(saved.split(separator: "|").map(String.init))
                        if isSaved { ids.remove(channel.id) } else { ids.insert(channel.id) }
                        saved = ids.sorted().joined(separator: "|")
                      }
                      Button("Automática") { watch = channel.play() }
                      ForEach(0..<max(channel.ids.count, channel.links.count), id: \.self) { i in
                        Button("Señal \(i+1)") { watch = channel.play(i) }
                      }
                    }
                }
              }
            }.scrollIndicators(.hidden)
          }
        }
        if sport && !favoritesOnly { ForEach(fixtures) { row in events(row.id, row.tiles) } }
        Text(
          "Mantén pulsado un canal para elegir la señal. En P2P otros participantes pueden ver tu dirección IP."
        ).font(.footnote).foregroundStyle(.secondary)
      }.padding()
    }.navigationTitle("TV en directo").searchable(text: $query, prompt: "Buscar canal")
      .toolbar {
        ToolbarItem(placement: .topBarTrailing) {
          Button {
            favoritesOnly.toggle()
          } label: {
            Image(systemName: favoritesOnly ? "star.fill" : "star")
          }.accessibilityLabel("Mis canales")
        }
      }.alert(
        "TV en directo", isPresented: Binding(get: { !info.isEmpty }, set: { if !$0 { info = "" } })
      ) {
        Button("Aceptar") { info = "" }
      } message: {
        Text(info)
      }
      .task {
        while !Task.isCancelled {
          if watch == nil && !busy { await load() }
          do { try await Task.sleep(for: .seconds(120)) } catch { break }
        }
      }.refreshable { await load() }
      .fullScreenCover(item: $watch) { Watch(request: $0) }
  }
  func load() async {
    busy = true
    defer { busy = false }
    async let publicList = try? Service.fetch("https://www.tdtchannels.com/lists/tv.m3u8")
    let path = Bundle.main.path(forResource: "MatchSources", ofType: "plist") ?? ""
    let urls = NSArray(contentsOfFile: path) as? [String] ?? []
    let lists = await withTaskGroup(of: (Int, String).self) { tasks in
      for (i, u) in urls.enumerated() {
        tasks.addTask {
          let d = try? await Service.fetch(u)
          return (i, String(decoding: d ?? Data(), as: UTF8.self))
        }
      }
      var ordered = [Int: String]()
      for await (i, value) in tasks { ordered[i] = value }
      return ordered.keys.sorted().compactMap { ordered[$0] }
    }
    let channels = MPGCOperatorChannels(lists)
    let groups = MPGCOperatorRows(channels, nil) as? [Fields] ?? []
    if !groups.isEmpty {
      rows = groups.map {
        StationRow(id: $0.str("name"), items: $0.list("items").map(Station.init))
      }
    }
    if let d = await publicList {
      let all = MPGCGuide.channels(fromM3U: String(decoding: d, as: UTF8.self)) as? [Fields] ?? []
      let buckets = Dictionary(grouping: all, by: { $0.str("group") })
      publicRows = buckets.keys.sorted().map {
        StationRow(id: $0, items: (buckets[$0] ?? []).map(Station.init))
      }
    }
    if rows.isEmpty { sport = false }
    busy = false
    let payload = await SportSchedule.load(publicRows.flatMap(\.items), lists)
    if !Task.isCancelled {
      current = payload.0
      fixtures = payload.1
    }
  }
}
struct EventTile: Identifiable {
  let name: String, league: String, home: String, away: String
  let start: Date
  let confirmed: Bool
  let station: Station
  var id: String { name + league + String(start.timeIntervalSince1970) + station.key }
  init(_ item: Fields) {
    name = item.str("name")
    league = item.str("fixture").isEmpty ? item.str("station") : item.str("fixture")
    home = item.str("homeBadge")
    away = item.str("awayBadge")
    start = item["start"] as? Date ?? .distantPast
    confirmed = item["confirmed"] as? Bool ?? false
    station = Station(item["tune"] as? Fields ?? item)
  }
}
struct EventRow: Identifiable {
  let id: String
  let tiles: [EventTile]
}
enum SportSchedule {
  static func load(_ stations: [Station], _ feeds: [String]) async -> ([EventTile], [EventRow]) {
    let now = Date()
    let day = DateFormatter()
    day.locale = Locale(identifier: "en_US_POSIX")
    day.timeZone = TimeZone(secondsFromGMT: 0)
    day.dateFormat = "yyyy-MM-dd"
    let range =
      "fromDate=" + day.string(from: now.addingTimeInterval(-10800)) + "&toDate="
      + day.string(from: now.addingTimeInterval(45 * 86400))
    let espn = "https://site.api.espn.com/apis/site/v2/sports/"
    let urls = [
      "https://www.laliga.com/iframes/external-consumer-broadcast",
      "https://match.uefa.com/v5/matches?competitionId=1&" + range + "&limit=100&offset=0",
      "https://www.futbolenlatv.es/competicion/copa-del-rey",
      "https://www.tdtchannels.com/epg/TV.xml.gz", "https://www.futbolenlatv.es/",
      "https://www.futbolenlatv.es/deporte/baloncesto", espn + "soccer/all/scoreboard?limit=300",
      espn + "basketball/nba/scoreboard", espn + "racing/f1/scoreboard",
      espn + "soccer/esp.copa_del_rey/scoreboard",
    ]
    var data = [Int: Data]()
    await withTaskGroup(of: (Int, Data).self) { g in
      for (i, u) in urls.enumerated() { g.addTask { (i, (try? await Service.fetch(u)) ?? Data()) } }
      for await (i, d) in g { data[i] = d }
    }
    guard !Task.isCancelled else { return ([], []) }
    let ops = MPGCOperatorChannels(feeds) as? [Fields] ?? []
    let guide = MPGCGuide(data[3], at: now) ?? MPGCGuide()
    let channels: [Fields] = stations.map {
      ["id": $0.key, "name": $0.name, "sources": $0.links, "group": ""]
    }
    guide.channels = channels
    var scores = [Fields]()
    for i in 6...9 { scores += MPGCScoreboard(data[i], i == 8 ? "f1" : "teams") as? [Fields] ?? [] }
    let domestic =
      (MPGCFixtures(data[0], 0) as? [Fields] ?? []) + (MPGCCopa(data[2]) as? [Fields] ?? [])
    let upcoming = MPGCUpcoming(domestic, MPGCFixtures(data[1], 1), [], now)
    var games = MPGCVerifiedGames(upcoming, scores) as? [Fields] ?? []
    let others =
      (MPGCStationGuide(data[4], "Fútbol") as? [Fields] ?? [])
      + (MPGCStationGuide(data[5], "Baloncesto") as? [Fields] ?? [])
    games += MPGCExtraGames(others, scores, games, channels + ops) as? [Fields] ?? []
    let events = MPGCLiveBroadcasts(guide.events(at: now), ops, scores, now)
    let rows = MPGCSportsRows(events, channels, games, now) as? [Fields] ?? []
    let sections = rows.map { row in
      EventRow(id: row.str("name"), tiles: row.list("items").map(EventTile.init))
    }
    return (
      sections.first { $0.id == "Ahora en deportes" }?.tiles ?? [],
      sections.filter { $0.id != "Ahora en deportes" && $0.id != "Canales deportivos" }
    )
  }
}
