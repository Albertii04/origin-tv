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
  @State private var current = [Station]()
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
        if sport && query.isEmpty && !current.isEmpty {
          Text("Ahora en deportes").font(.headline)
          ScrollView(.horizontal) {
            HStack {
              ForEach(current) { item in
                Button {
                  watch = item.play()
                } label: {
                  VStack(alignment: .leading, spacing: 10) {
                    Label("En directo", systemImage: "dot.radiowaves.left.and.right").font(
                      .caption.bold()
                    ).foregroundStyle(.mint)
                    Text(item.name).font(.title3.bold()).lineLimit(3).multilineTextAlignment(
                      .leading)
                  }.padding().frame(width: 290, height: 140, alignment: .leading)
                    .background(
                      LinearGradient(
                        colors: [.indigo, .blue.opacity(0.35)], startPoint: .topLeading,
                        endPoint: .bottomTrailing), in: .rect(cornerRadius: 18))
                }.buttonStyle(.plain)
              }
            }
          }.scrollIndicators(.hidden)
        }
        ForEach(sport ? rows : publicRows) { group in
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
        Text(
          "Mantén pulsado un canal para elegir la señal. En P2P otros participantes pueden ver tu dirección IP."
        ).font(.footnote).foregroundStyle(.secondary)
      }.padding()
    }.navigationTitle("TV en directo").searchable(text: $query, prompt: "Buscar canal")
      .task { if rows.isEmpty { await load() } }.refreshable { await load() }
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
    let stations = publicRows.flatMap(\.items)
    guard !stations.isEmpty,
      let data = try? await Service.fetch("https://www.tdtchannels.com/epg/TV.xml.gz")
    else { return }
    let active = await Task.detached(priority: .utility) {
      let now = Date()
      guard let guide = MPGCGuide(data, at: now) else { return [Station]() }
      guide.channels = stations.map {
        ["id": $0.key, "name": $0.name, "sources": $0.links, "group": ""]
      }
      let events = guide.events(at: now)
      let sports = MPGCSportsRows(events, guide.channels, [], now) as? [Fields] ?? []
      return sports.first(where: { $0.str("name") == "Ahora en deportes" })?.list("items").map(
        Station.init) ?? []
    }.value
    if !Task.isCancelled { current = active }
  }
}
