import SwiftUI

@main struct PhoneApp: App {
  @StateObject var library = Library()
  var body: some Scene {
    WindowGroup {
      TabView {
        NavigationStack { Browse() }.tabItem { Label("Inicio", systemImage: "house") }
        NavigationStack { Browse(group: "Buscar") }.tabItem {
          Label("Buscar", systemImage: "magnifyingglass")
        }
        NavigationStack { Live() }.tabItem { Label("Directo", systemImage: "tv") }
        NavigationStack { Browse(group: "Mi lista") }.tabItem {
          Label("Mi lista", systemImage: "bookmark")
        }
        NavigationStack { Account() }.tabItem {
          Label("Ajustes", systemImage: "person.crop.circle")
        }
      }.environmentObject(library).preferredColorScheme(.dark).tint(.mint)
        .task {
          library.restore()
          await library.sync()
        }
    }
  }
}
struct Art: View {
  let path: String
  var body: some View {
    GeometryReader { geo in
      AsyncImage(url: URL(string: path)) { img in
        img.resizable().scaledToFill().frame(width: geo.size.width, height: geo.size.height)
          .clipped()
      } placeholder: {
        LinearGradient(
          colors: [.indigo.opacity(0.35), .gray.opacity(0.2)], startPoint: .topLeading,
          endPoint: .bottomTrailing)
      }
    }
  }
}
struct Browse: View {
  @EnvironmentObject var library: Library
  var group = "Inicio"
  @State var query = ""
  @State var rows = [Shelf]()
  @State var category = "Todo"
  @State var loading = true
  var provider: Bool { Service.platforms.contains(group) }
  var title: String {
    Service.platforms.firstIndex(of: group).map { Service.names[$0] }
      ?? (group == "Inicio" ? "MPGC.TV" : group)
  }
  var body: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 22) {
        if group == "Inicio" && query.isEmpty {
          if let first = rows.first?.films.first {
            NavigationLink {
              Detail(film: first)
            } label: {
              ZStack(alignment: .bottomLeading) {
                Art(path: first.background.isEmpty ? first.poster : first.background)
                  .frame(height: 230).frame(maxWidth: .infinity)
                LinearGradient(
                  colors: [.clear, .black.opacity(0.88)], startPoint: .center, endPoint: .bottom)
                Text(first.name).bold().font(.title2).padding()
              }.frame(height: 230).clipShape(.rect(cornerRadius: 22))
            }.buttonStyle(.plain)
          }
          HStack(spacing: 8) {
            ForEach(Service.platforms.indices, id: \.self) { i in
              NavigationLink {
                Browse(group: Service.platforms[i])
              } label: {
                Image(Service.platforms[i]).resizable().aspectRatio(5 / 3, contentMode: .fit)
                  .clipShape(.rect(cornerRadius: 8)).accessibilityLabel(Service.names[i])
              }
            }
          }
        }
        if group != "Mi lista" {
          Picker("Categoría", selection: $category) {
            ForEach(
              provider
                ? ["Todo", "Películas", "Series"] : ["Todo", "Películas", "Series", "Anime"],
              id: \.self
            ) { Text($0) }
          }.pickerStyle(.segmented)
        }
        if ["Mi lista", "Inicio"].contains(group) && query.isEmpty && category == "Todo" {
          rail(Shelf(name: "Seguir viendo", films: library.history))
        }
        if group == "Mi lista" {
          rail(
            Shelf(
              name: "Guardados",
              films: library.films.filter {
                query.isEmpty || $0.name.localizedCaseInsensitiveContains(query)
              }))
          if library.films.isEmpty && library.history.isEmpty {
            ContentUnavailableView("Aún no has guardado títulos", systemImage: "bookmark")
          }
        } else if loading {
          ProgressView().frame(maxWidth: .infinity)
        } else if rows.isEmpty {
          ContentUnavailableView(
            "Sin resultados", systemImage: "magnifyingglass",
            description: Text("Prueba otra búsqueda o desliza hacia abajo para actualizar."))
        } else {
          ForEach(rows) { row in rail(row) }
        }
      }.padding(.horizontal, 16).padding(.bottom, 40)
    }.navigationTitle(title).navigationBarTitleDisplayMode(.inline)
      .searchable(
        text: $query,
        placement: .navigationBarDrawer(displayMode: group == "Buscar" ? .always : .automatic),
        prompt: "Buscar en " + title
      )
      .task(id: query + category) { await load() }.refreshable { await load() }
  }
  @ViewBuilder func rail(_ row: Shelf) -> some View {
    if !row.films.isEmpty {
      VStack(alignment: .leading, spacing: 10) {
        Text(row.name).font(.title3.bold())
        ScrollView(.horizontal) {
          LazyHStack(alignment: .top, spacing: 12) {
            ForEach(row.films) { film in
              NavigationLink {
                Detail(film: film)
              } label: {
                VStack(alignment: .leading) {
                  Art(path: film.poster).frame(width: 119, height: 178).clipShape(
                    .rect(cornerRadius: 13))
                  Text(film.name).font(.caption.weight(.medium)).lineLimit(2)
                    .multilineTextAlignment(.leading)
                }.frame(width: 119)
              }.buttonStyle(.plain)
            }
          }.scrollTargetLayout()
        }.scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden)
      }
    }
  }
  func load() async {
    guard group != "Mi lista" else { return }
    loading = true
    let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
    if !search.isEmpty { try? await Task.sleep(for: .milliseconds(340)) }
    if Task.isCancelled { return }
    let types =
      category == "Películas" ? ["movie"] : category == "Series" ? ["series"] : ["movie", "series"]
    if provider {
      let recent = library.history.map(\.id)
      let code = group
      async let movies = Service.platform(code, type: "movie", query: search, history: recent)
      async let series = Service.platform(code, type: "series", query: search, history: recent)
      let left = await movies
      let right = await series
      guard !Task.isCancelled else { return }
      var output = [Shelf]()
      for n in 0..<max(left.count, right.count) {
        if types.contains("movie") && left.indices.contains(n) { output.append(left[n]) }
        if types.contains("series") && right.indices.contains(n) { output.append(right[n]) }
      }
      rows = output
      loading = false
      return
    }
    let groups =
      category == "Anime" ? ["Anime"] : search.isEmpty ? ["Popular", "Novedades"] : ["Resultados"]
    var result = [Shelf]()
    await withTaskGroup(of: (Int, Shelf).self) { tasks in
      for (g, kind) in groups.enumerated() {
        for (i, t) in types.enumerated() {
          tasks.addTask {
            let films = await Service.catalog(t, kind, query: search)
            let prefix = t == "series" ? "Series" : "Películas"
            return (
              g * 2 + i,
              Shelf(
                name: prefix
                  + (kind == "Novedades" ? " recientes" : search.isEmpty ? " populares" : ""),
                films: films)
            )
          }
        }
      }
      var ordered = [Int: Shelf]()
      for await (n, r) in tasks where !r.films.isEmpty { ordered[n] = r }
      for k in ordered.keys.sorted() {
        guard let r = ordered[k] else { continue }
        result.append(r)

      }
    }
    if !Task.isCancelled {
      rows = result
      loading = false
    }
  }
}
struct Detail: View {
  let film: Film
  @EnvironmentObject var library: Library
  @State private var meta = Fields()
  @State private var episode = ""
  @State private var season = 1
  @State private var choices = [Choice]()
  @State private var loading = true
  @State private var watch: Playback?
  @AppStorage("language") var language = "es"
  @AppStorage("alfa") var alfa = true
  @AppStorage("balandro") var balandro = true
  var videos: [Fields] {
    meta.list("videos").filter { $0["season"] is Int && !$0.str("id").isEmpty }
  }
  var seasons: [Int] { Set(videos.compactMap { $0["season"] as? Int }).sorted() }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        Art(path: film.background.isEmpty ? film.poster : film.background).frame(height: 240).frame(
          maxWidth: .infinity
        ).clipped()
        VStack(alignment: .leading, spacing: 16) {
          Text(film.name).font(.largeTitle.bold())
          Text(
            [film.year, meta.str("runtime"), meta.str("imdbRating")].filter { !$0.isEmpty }.joined(
              separator: "   ·   ")
          ).foregroundStyle(.secondary)
          HStack {
            Button {
              open(choices)
            } label: {
              Label(
                UserDefaults.standard.double(forKey: library.account + episode + ".time") > 0
                  ? "Reanudar" : "Reproducir", systemImage: "play.fill"
              ).frame(maxWidth: .infinity)
            }.buttonStyle(.borderedProminent).disabled(loading || choices.isEmpty)
            Button {
              library.toggle(film)
            } label: {
              Image(
                systemName: library.films.contains(where: { $0.id == film.id })
                  ? "checkmark" : "plus")
            }.buttonStyle(.bordered).accessibilityLabel("Mi lista")
          }.controlSize(.large)
          Text(meta.str("description").isEmpty ? film.synopsis : meta.str("description")).font(
            .callout)
          if !seasons.isEmpty {
            Picker("Temporada", selection: $season) {
              ForEach(seasons, id: \.self) { Text("Temporada \($0)").tag($0) }
            }
            .onChange(of: season) { _, s in
              if !videos.contains(where: { $0.str("id") == episode && $0["season"] as? Int == s }) {
                episode = videos.first { $0["season"] as? Int == s }?.str("id") ?? ""
              }
            }
            Picker("Episodio", selection: $episode) {
              ForEach(videos.indices, id: \.self) { i in
                let v = videos[i]
                if v["season"] as? Int == season {
                  Text("\(v["episode"] as? Int ?? 0) · " + v.str("title")).tag(v.str("id"))
                }
              }
            }
          }
          Text("Fuentes").font(.headline)
          if loading {
            ProgressView("Buscando fuentes…")
          } else if choices.isEmpty {
            Text("Sin fuentes compatibles. Revisa la cuenta y los proveedores en Ajustes.")
          }
          ForEach(choices) { c in
            Button {
              open([c])
            } label: {
              VStack(alignment: .leading) {
                Text(c.label.isEmpty ? "Reproducir" : c.label).font(.subheadline).lineLimit(3)
                Text(c.hash.isEmpty ? "Directo" : "P2P").font(.caption).foregroundStyle(.secondary)
              }.frame(maxWidth: .infinity, alignment: .leading).padding().background(
                .thinMaterial, in: .rect(cornerRadius: 15))
            }.buttonStyle(.plain)
          }
        }.padding(.horizontal)
      }
    }.task {
      let r = await Service.json(Service.base + "/meta/" + film.type + "/" + film.id + ".json")
      meta = r["meta"] as? Fields ?? [:]
      let previous = UserDefaults.standard.string(forKey: library.account + film.id + ".episode")
      let v =
        videos.first { $0.str("id") == previous } ?? videos.first { $0["season"] as? Int == 1 }
        ?? videos.first
      season = v?["season"] as? Int ?? 1
      episode = v?.str("id") ?? film.id
    }.task(id: episode + library.addons.joined()) {
      guard !episode.isEmpty else { return }
      choices = []
      loading = true
      let values = await Service.streams(
        film, episode, library.addons, (alfa ? 2 : 0) + (balandro ? 1 : 0), language)
      if !Task.isCancelled {
        choices = values
        loading = false
      }
    }.fullScreenCover(item: $watch) { Watch(request: $0) }
  }
  func open(_ options: [Choice]) {
    watch = Playback(name: film.name, choices: options, film: film, episode: episode)
  }
}
struct Account: View {
  @EnvironmentObject var library: Library
  @AppStorage("language") var language = "es"
  @AppStorage("alfa") var alfa = true
  @AppStorage("balandro") var balandro = true
  @State var email = ""
  @State var password = ""
  @State var busy = false
  var body: some View {
    Form {
      Section("Stremio") {
        if library.signedIn {
          Text("\(library.addons.count) complementos de reproducción")
          Button("Actualizar biblioteca") { Task { await library.sync() } }
          Button("Cerrar sesión", role: .destructive) { library.logout() }
        } else {
          TextField("Correo electrónico", text: $email).textInputAutocapitalization(.never)
            .keyboardType(.emailAddress).textContentType(.username)
          SecureField("Contraseña", text: $password).textContentType(.password)
          Button("Iniciar sesión") {
            Task {
              busy = true
              await library.login(email, password)
              password = ""
              busy = false
            }
          }.disabled(busy || email.isEmpty || password.isEmpty)
        }
        if !library.message.isEmpty { Text(library.message) }
      }
      Section("Reproducción") {
        Picker("Idioma preferido", selection: $language) {
          Text("Castellano").tag("es")
          Text("Inglés").tag("en")
        }
        Toggle("Balandro", isOn: $balandro)
        Toggle("Alfa", isOn: $alfa)
        Text("En P2P otros participantes pueden ver tu dirección IP.").font(.footnote)
          .foregroundStyle(.secondary)
      }
      Section("MPGC.TV") {
        Text("iPhone · 4.27")
        Text("Los cambios en Mi lista y el progreso se guardan en este iPhone.").font(.footnote)
      }
    }.navigationTitle("Ajustes")
  }
}
