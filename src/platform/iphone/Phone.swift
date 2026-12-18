import SwiftUI

struct LaunchHost: UIViewRepresentable {
  func makeUIView(context: Context) -> MPLaunchHost { MPLaunchHost() }
  func updateUIView(_ uiView: MPLaunchHost, context: Context) {}
}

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
      }.overlay(LaunchHost().ignoresSafeArea().allowsHitTesting(false)).environmentObject(library).preferredColorScheme(.dark).tint(.mint)
        .task {
          library.loadProfiles()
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
struct PlatformBadge: View {
  let code: String
  var body: some View {
    if let image = MPPhoneBadge(code) {
      Image(uiImage: image).renderingMode(.original).resizable().aspectRatio(5 / 3, contentMode: .fit)
        .clipShape(.rect(cornerRadius: 7))
    } else {
      Text(Service.platforms.firstIndex(of: code).map { Service.names[$0] } ?? code)
    }
  }
}
struct Browse: View {
  @EnvironmentObject var library: Library
  @State var group = "Inicio"
  @State var genre = ""
  @State var order = "Popularidad"
  @State var genres = [String]()
  @State var savedMovies: Data?
  @State var savedShows: Data?
  @State var cachedCode = ""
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
        if (group == "Inicio" || provider) && query.isEmpty {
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
          if !provider {
            HStack(spacing: 8) {
              ForEach(Service.platforms.indices, id: \.self) { i in
                NavigationLink {
                  Browse(group: Service.platforms[i])
                } label: {
                  PlatformBadge(code: Service.platforms[i])
                    .clipShape(.rect(cornerRadius: 8)).accessibilityLabel(Service.names[i])
                }
              }
            }
          }
        }
        if provider {
          HStack {
            Menu {
              Picker("Género", selection: $genre) {
                Text("Todos").tag("")
                ForEach(genres, id: \.self) { Text($0).tag($0) }
              }
            } label: {
              Label(
                genre.isEmpty ? "Géneros" : genre, systemImage: "line.3.horizontal.decrease.circle")
            }
            Spacer()
            Menu {
              Picker("Ordenar", selection: $order) {
                ForEach(["Popularidad", "Estreno", "Valoración", "Título"], id: \.self) { Text($0) }
              }
            } label: {
              Label(order, systemImage: "arrow.up.arrow.down")
            }
          }.font(.subheadline)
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
    }.navigationTitle(provider ? "" : title).navigationBarTitleDisplayMode(.inline)
      .toolbar {
        if provider {
          ToolbarItem(placement: .principal) {
            Menu {
              ForEach(Service.platforms.indices, id: \.self) { i in
                Button(Service.names[i]) {
                  query = ""
                  category = "Todo"
                  genre = ""
                  order = "Popularidad"
                  rows = []
                  group = Service.platforms[i]
                }
              }
            } label: {
              HStack {
                PlatformBadge(code: group).frame(width: 60, height: 36)
                Image(systemName: "chevron.down").font(.caption)
              }
            }.accessibilityLabel("Cambiar plataforma. " + title)
          }
        } else if group == "Inicio" {
          ToolbarItem(placement: .topBarLeading) {
            Menu {
              ForEach(library.profiles) { profile in
                Button(profile.name) { library.select(profile.id) }
              }
            } label: {
              Image(systemName: "person.crop.circle.fill")
            }.accessibilityLabel("Perfil " + library.profileName)
          }
        }
      }
      .searchable(
        text: $query,
        placement: .navigationBarDrawer(
          displayMode: group == "Buscar" || provider ? .always : .automatic),
        prompt: "Buscar en " + title
      )
      .task(id: [query, category, group, genre, order, library.active]) { await load() }.refreshable
    {
      cachedCode = ""
      await load()
    }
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
      if cachedCode != code {
        async let m = Service.platformData(code, "movie")
        async let t = Service.platformData(code, "series")
        let pair = await (m, t)
        guard !Task.isCancelled, code == group else { return }
        savedMovies = pair.0
        savedShows = pair.1
        if pair.0 != nil && pair.1 != nil { cachedCode = code }
        let items = [pair.0, pair.1].compactMap { $0 }.flatMap {
          MPGCTitles($0, "movie") as? [Fields] ?? []
        }
        genres = Set(items.flatMap { $0["genres"] as? [String] ?? [] }).sorted()
      }
      let left = Service.platformSections(
        savedMovies, type: "movie", query: search, history: recent, genre: genre, order: order)
      let right = Service.platformSections(
        savedShows, type: "series", query: search, history: recent, genre: genre, order: order)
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
  @State private var sourcePicker = false
  @State private var revision = 0
  @AppStorage("automatic") private var automatic = true
  @State private var loading = true
  @State private var watch: Playback?
  @AppStorage("language") var language = "es"
  @AppStorage("alfa") var alfa = true
  @AppStorage("balandro") var balandro = true
  @State private var advance = false
  @State private var chooseAfterDismiss = false
  @State private var playNext = false
  var nextVideo: Fields? {
    guard let index = videos.firstIndex(where: { $0.str("id") == episode }) else { return nil }
    return videos.dropFirst(index + 1).first { ($0["season"] as? Int ?? 0) > 0 }
  }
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
              if automatic { open(choices, automatic: true) } else { sourcePicker = true }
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
          if let id = (meta.list("trailerStreams") + meta.list("trailers")).map({ $0.str("ytId") })
            .first(where: { $0.range(of: "^[A-Za-z0-9_-]{11}$", options: .regularExpression) != nil }),
            let url = URL(string: "https://www.youtube.com/watch?v=" + id) {
            Link(destination: url) { Label("Tráiler en YouTube", systemImage: "play.rectangle") }
          }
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
          HStack {
            Text("Fuentes").font(.headline)
            Spacer()
            Picker("Idioma", selection: $language) {
              Text("Castellano").tag("es")
              Text("Inglés").tag("en")
            }
            Button {
              revision += 1
            } label: {
              Image(systemName: "arrow.clockwise")
            }.accessibilityLabel("Actualizar fuentes")
          }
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
      guard episode.isEmpty else { return }
      let r = await Service.json(Service.base + "/meta/" + film.type + "/" + film.id + ".json")
      meta = r["meta"] as? Fields ?? [:]
      let previous = UserDefaults.standard.string(forKey: library.account + film.id + ".episode")
      let v =
        videos.first { $0.str("id") == previous } ?? videos.first { $0["season"] as? Int == 1 }
        ?? videos.first
      season = v?["season"] as? Int ?? 1
      episode = v?.str("id") ?? film.id
    }.sheet(isPresented: $sourcePicker) {
      NavigationStack {
        List(choices) { choice in
          Button(choice.label.isEmpty ? "Directo" : choice.label) {
            sourcePicker = false
            open([choice])
          }
        }
        .navigationTitle("Elegir fuente").toolbar { Button("Cancelar") { sourcePicker = false } }
      }.presentationDetents([.medium, .large])
    }.task(id: [episode, library.addons.joined(), language, String(revision)]) {
      guard !episode.isEmpty else { return }
      choices = []
      loading = true
      let values = await Service.streams(
        film, episode, library.addons, (alfa ? 2 : 0) + (balandro ? 1 : 0), language)
      if !Task.isCancelled {
        choices = values
        loading = false
        if playNext {
          playNext = false
          if !values.isEmpty {
            if automatic { open(values, automatic: true) } else { sourcePicker = true }
          }
        }
      }
    }.fullScreenCover(item: $watch, onDismiss: {
      if chooseAfterDismiss {
        chooseAfterDismiss = false
        sourcePicker = true
        return
      }
      guard advance, let video = nextVideo else { return }
      advance = false
      playNext = true
      season = video["season"] as? Int ?? season
      episode = video.str("id")
    }) { request in
      Watch(request: request, next: nextVideo == nil ? nil : { advance = true },
            chooseSource: { chooseAfterDismiss = true })
    }
  }
  func open(_ options: [Choice], automatic: Bool = false) {
    let minutes = Int(meta.str("runtime").prefix(while: { $0.isNumber })) ?? 0
    watch = Playback(name: film.name, choices: options, film: film, episode: episode, automatic: automatic, minutes: minutes)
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
  @AppStorage("writeSync") var writeSync = false
  @AppStorage("subtitle") var subtitle = "off"
  @AppStorage("automatic") var automatic = true
  @State var profileName = ""
  @State var editing = false
  @State var editID: String?
  var body: some View {
    Form {
      Section("Perfiles") {
        ForEach(library.profiles) { profile in
          HStack {
            Button {
              library.select(profile.id)
            } label: {
              HStack {
                Image(systemName: "person.crop.circle.fill").foregroundStyle(
                  [Color.mint, .orange, .purple, .blue, .pink, .yellow][profile.tint % 6])
                Text(profile.name).foregroundStyle(.primary)
                Spacer()
                if profile.id == library.active { Image(systemName: "checkmark") }
              }
            }.buttonStyle(.borderless)
            Button {
              editID = profile.id
              profileName = profile.name
              editing = true
            } label: {
              Image(systemName: "pencil")
            }.buttonStyle(.borderless).accessibilityLabel("Editar perfil")
          }
        }
        if library.profiles.count < 6 {
          Button("Añadir perfil") {
            editID = nil
            profileName = ""
            editing = true
          }
        }
      }.alert("Nombre del perfil", isPresented: $editing) {
        TextField("Nombre", text: $profileName)
        Button("Guardar") {
          library.saveProfile(
            profileName, editID,
            library.profiles.first { $0.id == editID }?.tint ?? library.profiles.count)
        }
        Button("Cancelar", role: .cancel) {}
      }
      Section("Stremio") {
        if library.signedIn {
          Text("\(library.addons.count) complementos de reproducción")
          Toggle("Sincronizar lista y progreso del perfil principal", isOn: $writeSync)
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
      Section("Ace Stream") {
        Text("WARP se conecta al abrir cada directo P2P. Si falla, la reproducción se detiene hasta que decidas si continuar sin VPN.")
        Link("Condiciones de WARP", destination: URL(string: "https://www.cloudflare.com/public-resolver-mobile-terms/")!)
      }
      Section("Reproducción") {
        Picker("Idioma preferido", selection: $language) {
          Text("Castellano").tag("es")
          Text("Inglés").tag("en")
        }
        Picker("Subtítulos", selection: $subtitle) {
          Text("Desactivados").tag("off")
          Text("Castellano").tag("es")
          Text("Inglés").tag("en")
        }
        Toggle("Elegir fuente automáticamente", isOn: $automatic)
        Toggle("Balandro", isOn: $balandro)
        Toggle("Alfa", isOn: $alfa)
        Text("En P2P otros participantes pueden ver tu dirección IP.").font(.footnote)
          .foregroundStyle(.secondary)
      }
      Section("MPGC.TV") {
        Text("iPhone · 4.28")
        Text("Los perfiles secundarios guardan su lista y progreso solo en este iPhone.").font(
          .footnote)
      }
    }.navigationTitle("Ajustes")
  }
}
