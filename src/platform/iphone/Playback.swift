import AVKit
import SwiftUI

struct Playback: Identifiable {
  let id = UUID()
  var name: String
  var choices: [Choice] = []
  var channels: [String] = []
  var isLive: Bool { film == nil }
  var film: Film?
  var episode = ""
  var automatic = false
  var minutes = 0
}
struct CompatibilityVideo: UIViewRepresentable {
  let view: PhoneSurface
  func makeUIView(context: Context) -> PhoneSurface { view }
  func updateUIView(_ uiView: PhoneSurface, context: Context) {}
  static func dismantleUIView(_ uiView: PhoneSurface, coordinator: ()) { uiView.stop() }
}
@MainActor final class Session: ObservableObject {
  @Published var note = "Preparando la reproducción…"
  @Published var native: AVPlayer?
  @Published var surface: PhoneSurface?
  @Published var time = 0.0
  @Published var duration = 0.0
  @Published var paused = false
  @Published var tracks = [(Int, String, String)]()
  var ace: UnsafeMutableRawPointer?
  var directOnce = false
  @Published var warpFailed = false
  func blockDirect() {
    close()
    note = "Reproducción detenida"
    warpFailed = true
  }
  private var opened = Set<String>()
  private var started = false
  private var engineFailed = false
  private var formats = [String: String]()
  private var reason = ""
  @Published var finished = false
  @Published var audioID = "auto"
  @Published var subtitleID = "no"

  func releaseTorrents() {
    for id in opened { sbe_get().pointee.remove(id) }
    opened.removeAll()
  }
  func close() {
    native?.pause()
    native = nil
    surface?.stop()
    surface = nil
    if let ace {
      mpgc_ace_stop(ace)
      self.ace = nil
    }
    releaseTorrents()
    formats.removeAll()

    time = 0
    duration = 0
    paused = false
    tracks = []
  }
  func live(_ ids: [String]) async throws -> URL? {
    var next = 0
    var pending: [(UnsafeMutableRawPointer, String, Date)] = []
    defer { for (handle, _, _) in pending { mpgc_ace_stop(handle) } }
    while next < ids.count || !pending.isEmpty {
      try Task.checkCancellation()
      while pending.count < 3 && next < ids.count {
        let key = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        if let h = mpgc_ace_start(ids[next], key, directOnce ? 1 : 0) { pending.append((h, key, Date())) }
        next += 1
      }
      note = "Comprobando señales · \(next) de \(ids.count)"
      for i in pending.indices.reversed() {
        let (handle, key, date) = pending[i]
        let status = mpgc_ace_status(handle)
        if status == -3 && !directOnce {
          blockDirect()
          return nil
        }
        if status > 0 {
          ace = handle
          pending.remove(at: i)
          return URL(string: "http://127.0.0.1:\(status & 65535)/\(key).ts")
        }
        if status < 0 || date.timeIntervalSinceNow < -52 {
          mpgc_ace_stop(handle)
          pending.remove(at: i)
        }
      }
      try await Task.sleep(for: .milliseconds(180))
    }
    return nil
  }
  // The shared engine uses NUVIO_ENGINE_UPLOAD_LIMITED, which rejects a zero cap.
  func startEngine() throws {
    if started || engineFailed { return }
    let base = URL.cachesDirectory.appending(path: "MPGC")
    let files = base.appending(path: "video")
    try FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
    let result = sbe_get().pointee.start(
      base.path, files.path, 600 * 1024 * 1024, 256 * 1024, 32 * 1024 * 1024, 8 * 1024 * 1024)
    started = result == 0
    engineFailed = !started
    if !started { reason = "No se ha podido iniciar el motor P2P (\(result))." }
  }
  func resolve(_ c: Choice, episode: String) async throws -> URL? {
    try Task.checkCancellation()
    if c.hash.isEmpty { return URL(string: c.address) }
    try startEngine()
    guard started else { return nil }
    let api = sbe_get().pointee
    var magnet = "magnet:?xt=urn:btih:" + c.hash
    for tracker in c.trackers {
      magnet +=
        "&tr=" + (tracker.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")
    }
    guard api.open(magnet, c.hash) == 0 else {
      reason = "El motor no pudo abrir el torrent."
      return nil
    }
    opened.insert(c.hash)
    var selected: UInt32?
    var files = [sbe_file](repeating: sbe_file(), count: 256)
    for tick in 0..<120 {
      try await Task.sleep(for: .milliseconds(300))
      if tick % 3 == 0 {
        var stats = sbe_stats()
        _ = api.stats(&stats)
        note =
          selected == nil
          ? "Buscando pares · \(stats.peers) conectados"
          : "Cargando vídeo · \(stats.down_bps/1024) KiB/s"
      }
      if selected == nil {
        var count = api.files(c.hash, &files, Int32(files.count))
        if count == -2 {
          reason = "No se pudieron leer los datos del torrent."
          return nil
        }
        if count <= 0 { continue }
        if count > files.count {
          files = [sbe_file](repeating: sbe_file(), count: min(Int(count), 8192))
          count = api.files(c.hash, &files, Int32(files.count))
          if count <= 0 { continue }
        }
        let paths = files.prefix(Int(count)).map { file -> String in
          var path = file.path
          return withUnsafeBytes(of: &path) {
            String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self)
          }
        }
        let idx = PhoneFile.select(
          paths: paths, sizes: files.prefix(Int(count)).map { $0.size }, specified: c.index,
          episode: episode)
        guard let idx else {
          reason = "La fuente no contiene el episodio o vídeo solicitado."
          return nil
        }
        selected = UInt32(idx)
        formats[c.id] = (paths[idx] as NSString).pathExtension.lowercased()
      }
      guard let selected else { continue }
      var url = [CChar](repeating: 0, count: 2048)
      let r = api.stream(c.hash, selected, &url, 2048)
      if r < 0 {
        reason = "No se pudo preparar el archivo."
        return nil
      }
      if r == 1 { return URL(string: String(cString: url)) }
    }
    reason = "Se agotó el tiempo de espera del torrent sin recibir el vídeo."
    return nil
  }
  // The C selector owns one set of engine lanes on the main actor, just like tvOS.
  private static weak var selectorOwner: Session?
  private func automaticChoice(_ choices: [Choice], _ request: Playback, _ lang: String) async -> Choice? {
    guard !choices.isEmpty else { return nil }
    if choices.contains(where: { !$0.hash.isEmpty }) { try? startEngine() }
    let eligible = choices.filter { $0.hash.isEmpty || started }
    guard !eligible.isEmpty else { return nil }
    Self.selectorOwner = self
    defer {
      if Self.selectorOwner === self {
        mp_selection_cancel()
        Self.selectorOwner = nil
      }
    }
    guard mp_selection_begin(Int32(eligible.count), request.episode, lang == "es" ? "spa" : "eng",
      Int32(clamping: request.minutes), 0) != 0 else { return nil }
    for (i,c) in eligible.enumerated() {
      mp_selection_add(Int32(i), c.selectionURL, c.sourceName, c.sourceTitle, c.filename,
        c.videoSize, c.cacheHint)
    }
    note = "Comprobando fuentes y pistas de audio…"
    while !Task.isCancelled && Self.selectorOwner === self {
      let result = Int(mp_selection_poll())
      if result != -1 {
        guard eligible.indices.contains(result) else {
          reason = lang == "es"
            ? "No se ha podido confirmar una fuente disponible en castellano. Puedes elegir otra manualmente."
            : "No se ha encontrado una fuente para el idioma elegido. Puedes elegir otra en la ficha."
          return nil
        }
        let pick = eligible[result]
        if !pick.hash.isEmpty { opened.insert(pick.hash) }
        return pick
      }
      do { try await Task.sleep(for: .milliseconds(80)) } catch { return nil }
    }
    return nil
  }
  func openCompatibility(_ url: URL, _ resume: Double, _ lang: String, onDemand: Bool) {
    native?.pause()
    native = nil
    let v = PhoneSurface()
    v.onDemand = onDemand
    v.open(url, resume: resume, language: lang == "es" ? "es-ES,spa,es" : "eng,en")
    surface = v
    let subtitle = UserDefaults.standard.string(forKey: "subtitle") ?? "off"
    if subtitle == "off" {
      v.command("set sid no")
    } else {
      v.command("set slang " + (subtitle == "es" ? "spa,es" : "eng,en"))
    }
  }
  func chooseLanguage(_ item: AVPlayerItem, _ lang: String) async {
    let sub = UserDefaults.standard.string(forKey: "subtitle") ?? "off"
    for characteristic in [AVMediaCharacteristic.audible, .legible] {
      guard let group = try? await item.asset.loadMediaSelectionGroup(for: characteristic),
        !Task.isCancelled
      else { continue }
      let wanted = characteristic == .audible ? lang : sub
      if wanted == "off" {
        if group.allowsEmptySelection { item.select(nil, in: group) }
      } else if characteristic == .audible && wanted == "es" {
        var score: Int32 = -1
        for option in group.options {
          let code = option.extendedLanguageTag ?? option.locale?.identifier ?? ""
          let rank = mp_spanish_track(code, option.displayName)
          if rank > score {
            score = rank
            item.select(option, in: group)
          }
        }
      } else if let track = group.options.first(where: {
        $0.locale?.language.languageCode?.identifier == wanted
          || $0.extendedLanguageTag?.hasPrefix(wanted) == true
      }) {
        item.select(track, in: group)
      }
    }
  }
  func play(_ request: Playback, library: Library, lang: String) async {
    finished = false
    reason = ""
    engineFailed = false
    let session = AVAudioSession.sharedInstance()
    try? session.setCategory(.playback, mode: .moviePlayback)
    try? session.setActive(true)
    let key = library.account + request.episode + ".time"
    var resume = request.film == nil ? 0 : UserDefaults.standard.double(forKey: key)
    var pendingProgress: (Double, Double)?
    defer {
      if let film = request.film, let progress = pendingProgress {
        library.push(film, offset: progress.0, duration: progress.1, episode: request.episode)
      }
    }
    var choices = request.choices
    if !request.channels.isEmpty {
      guard let url = try? await live(request.channels), let c = Choice(local: url) else {
        if warpFailed { return }
        note = "Ninguna señal ha avanzado. Prueba más tarde."
        finished = true
        return
      }
      choices = [c]
    }
    let total = choices.count
    while !choices.isEmpty {
      guard !Task.isCancelled else {
        close()
        return
      }
      let i = total - choices.count
      let c: Choice
      if request.automatic && !request.isLive {
        guard let pick = await automaticChoice(choices, request, lang) else { break }
        c = pick
      } else {
        c = choices[0]
      }
      choices.removeAll { $0.id == c.id }
      guard let url = try? await resolve(c, episode: request.episode), !Task.isCancelled else {
        close()
        continue
      }
      let ext = formats[c.id] ?? url.pathExtension.lowercased()
      let compatible = !["mkv", "avi", "ts", "webm", "m2ts", "flv"].contains(ext)
      note = "Preparando vídeo · \(i+1) de \(total)"
      if compatible {
        let player = AVPlayer(url: url)
        native = player
        if let item = player.currentItem {
          if !request.isLive { item.preferredForwardBufferDuration = Double(MP_BUFFER_SECONDS) }
          Task { await self.chooseLanguage(item, lang) }
        }
        if resume > 0 {
          player.seek(
            to: CMTime(seconds: resume, preferredTimescale: 600), completionHandler: { _ in })
        }
        player.play()
      } else {
        openCompatibility(url, resume, lang, onDemand: !request.isLive)
      }
      var last = 0.0
      var stuck = 0
      var playing = false
      var selectedAudio = false
      while !Task.isCancelled {
        do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
        if let ace, !directOnce && (mpgc_ace_status(ace) == -3 || mp_warp_active() == 0) {
          blockDirect()
          return
        }
        if let native {
          if native.currentItem?.status == .failed
            || (native.currentItem?.status == .readyToPlay && !playing && stuck > 8
              && native.currentItem?.presentationSize == .zero)
          {
            openCompatibility(url, max(resume, time), lang, onDemand: !request.isLive)
            stuck = 0
            continue
          }
          time = native.currentTime().seconds
          duration = native.currentItem?.duration.seconds ?? 0
          paused = native.timeControlStatus == .paused
        } else if let surface {
          if surface.number("finished") > 0 {
            reason = "No se pudo decodificar el vídeo o se cerró la conexión."
            break
          }
          time = surface.number("time-pos")
          duration = surface.number("duration")
          audioID = surface.text("aid") ?? "auto"
          subtitleID = surface.text("sid") ?? "no"
          if tracks.isEmpty || Int(surface.number("track-list/count")) != tracks.count + 1 {
            let count = Int(surface.number("track-list/count"))
            var score: Int32 = -1
            var preferred: Int?
            tracks = (0..<min(count, 100)).compactMap { j in
              let prefix = "track-list/\(j)/"
              let type = surface.text(prefix + "type") ?? ""
              guard type == "audio" || type == "sub" else { return nil }
              if !selectedAudio && lang == "es" && type == "audio" && !request.isLive {
                let rank = mp_spanish_track(surface.text(prefix + "lang") ?? "", surface.text(prefix + "title") ?? "")
                if rank > score {
                  score = rank
                  preferred = Int(surface.number(prefix + "id"))
                }
              }
              let title = [surface.text(prefix + "lang"), surface.text(prefix + "title")].compactMap
              { $0 }.joined(separator: " ")
              return (Int(surface.number(prefix + "id")), type, title)
            }
            if let preferred {
              selectedAudio = true
              if audioID != String(preferred) { surface.command("set aid " + String(preferred)) }
            }
          }
        } else {
          return
        }
        if !time.isFinite { time = 0 }
        if !duration.isFinite { duration = 0 }
        if time > last && time > 0
          && (native == nil || native?.currentItem?.presentationSize != .zero)
        {
          stuck = 0
          if !playing, let film = request.film { library.played(film, request.episode) }
          playing = true
          note = ""
          if let film = request.film {
            let offset = duration > 0 && time > duration - min(15, duration * 0.05) ? 0 : time
            pendingProgress = (offset, duration)
            UserDefaults.standard.set(
              Date().timeIntervalSince1970, forKey: library.account + film.id + ".updated")
            UserDefaults.standard.set(offset, forKey: key)
          }
        } else if !paused || !playing {
          stuck += 1
        }
        // Report a data wait only when the player confirms buffering. A pause,
        // a slow frame or the number of connected peers alone is not evidence.
        if !request.isLive && !c.hash.isEmpty && !paused && stuck >= 4 && stuck % 2 == 0 {
          let waiting = native?.timeControlStatus == .waitingToPlayAtSpecifiedRate
            || surface?.text("paused-for-cache") == "yes"
          if waiting {
            var stats = sbe_stats()
            if sbe_get().pointee.stats(&stats) == 0 {
              let peers = stats.peers == 1 ? "1 par" : "\(stats.peers) pares"
              note = "Cargando vídeo · \(peers) · \(stats.down_bps / 1024) KiB/s"
            }
          }
        }
        last = time
        if stuck > 44 {
          if native != nil && !playing {
            openCompatibility(url, resume, lang, onDemand: !request.isLive)
            stuck = 0
            continue
          }
          reason = "La señal se ha detenido o no ha enviado vídeo en 22 segundos."
          break
        }
      }
      let completed = duration > 0 && time >= duration - 2
      close()
      if playing && completed {
        note = "Reproducción finalizada"
        return
      }
      if playing { resume = UserDefaults.standard.double(forKey: key) }
    }
    if !Task.isCancelled {
      note = reason.isEmpty ? "No hay fuentes reproducibles para este título." : reason
      finished = true
    }
  }
}
extension Choice {
  init?(local url: URL) {
    guard url.host == "127.0.0.1" else { return nil }
    self.init(loopback: url)
  }
}
struct SystemPlayer: UIViewControllerRepresentable {
  let player: AVPlayer
  let isLive: Bool
  func makeUIViewController(context: Context) -> AVPlayerViewController {
    let controller = AVPlayerViewController()
    controller.requiresLinearPlayback = isLive
    controller.player = player
    controller.showsPlaybackControls = true
    controller.allowsPictureInPicturePlayback = true
    controller.videoGravity = .resizeAspect
    return controller
  }
  func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
    if controller.player !== player { controller.player = player }
  }
}
struct Watch: View {
  let request: Playback
  var next: (() -> Void)? = nil
  var chooseSource: (() -> Void)? = nil
  @EnvironmentObject var library: Library
  @Environment(\.dismiss) var dismiss
  @AppStorage("language") var language = "es"
  @StateObject private var engine = Session()
  @State private var controls = true
  @State private var retry = 0
  @State private var askWarp = false
  var body: some View {
    ZStack {
      Color.black.ignoresSafeArea()
      if let av = engine.native { SystemPlayer(player: av, isLive: request.isLive).ignoresSafeArea() }
      if let surface = engine.surface {
        CompatibilityVideo(view: surface).ignoresSafeArea().onTapGesture { controls.toggle() }
      }
      if request.isLive && engine.note.isEmpty {
        VStack {
          HStack {
            Label {
              Text("EN DIRECTO").font(.caption.bold())
            } icon: { Image(systemName: "circle.fill").font(.caption2).foregroundStyle(.red) }
              .padding(.horizontal, 12).padding(.vertical, 7).background(.ultraThinMaterial, in: Capsule())
            if controls && !request.channels.isEmpty {
              TimelineView(.periodic(from: .now, by: 1)) { _ in
                    let active = mp_warp_active() == 1
                    Label {
                        Text("VPN").bold().strikethrough(!active)
                    } icon: {
                        Image(systemName: active ? "shield.fill" : "shield.slash")
                    }
                    .foregroundStyle(active ? Color.mint : Color.orange)
                    .accessibilityLabel(active ? "WARP activo" : "Conexión sin WARP")
                }
              .font(.caption).padding(8).background(.ultraThinMaterial, in: Capsule())
            }
            Spacer()
          }.padding(.leading, 16).padding(.top, 62)
          Spacer()
        }.allowsHitTesting(false)
      }
      if !engine.note.isEmpty {
        VStack(spacing: 16) {
          if !engine.finished && engine.note != "Reproducción finalizada" { ProgressView() }
          Text(engine.note).multilineTextAlignment(.center)
          if engine.note == "Reproducción finalizada", let next {
            Button("Siguiente episodio") { next(); dismiss() }.buttonStyle(.borderedProminent)
          }
          if engine.finished {
            if request.automatic, !request.isLive, let chooseSource {
              Button("Elegir fuente") { chooseSource(); dismiss() }.buttonStyle(.borderedProminent)
            }
            Button("Reintentar") { retry += 1 }.buttonStyle(.bordered)
          }
        }.padding().background(
          .ultraThinMaterial, in: .rect(cornerRadius: 18))
      }
      if (controls && engine.surface != nil) || !engine.note.isEmpty {
        VStack {
          HStack {
            Button {
              dismiss()
            } label: {
              Image(systemName: "xmark.circle.fill").font(.title)
            }.accessibilityLabel("Cerrar")
            Text(request.name).lineLimit(1)
            Spacer()
            if let v = engine.surface {
              Menu {
                Picker(
                  "Audio",
                  selection: Binding(
                    get: { engine.audioID },
                    set: {
                      engine.audioID = $0
                      v.command("set aid " + $0)
                    })
                ) {
                  ForEach(engine.tracks.indices, id: \.self) { i in
                    let t = engine.tracks[i]
                    if t.1 == "audio" { Text(t.2.isEmpty ? "Pista \(t.0)" : t.2).tag(String(t.0)) }
                  }
                }
                Picker(
                  "Subtítulos",
                  selection: Binding(
                    get: { engine.subtitleID },
                    set: {
                      engine.subtitleID = $0
                      v.command("set sid " + $0)
                    })
                ) {
                  Text("Desactivados").tag("no")
                  ForEach(engine.tracks.indices, id: \.self) { i in
                    let t = engine.tracks[i]
                    if t.1 == "sub" { Text(t.2.isEmpty ? "Pista \(t.0)" : t.2).tag(String(t.0)) }
                  }
                }
                if !request.isLive {
                  Menu("Velocidad") {
                    ForEach([0.75, 1, 1.25, 1.5, 2], id: \.self) { speed in
                      Button("\(speed.formatted())×") { v.command("set speed \(speed)") }
                    }
                  }
                }
              } label: {
                Image(systemName: "captions.bubble").font(.title2)
              }.accessibilityLabel("Audio y subtítulos")
            }
          }.padding().background(.black.opacity(0.38))
          Spacer()
          if let v = engine.surface {
            VStack {
              if !request.isLive && engine.duration > 0 {
                Slider(
                  value: Binding(
                    get: { min(engine.duration, max(0, engine.time)) },
                    set: { v.command("seek \($0) absolute") }), in: 0...engine.duration
                ).tint(.mint).accessibilityLabel("Posición")
              }
              HStack(spacing: 45) {
                if !request.isLive {
                  Button {
                    v.command("seek -10")
                  } label: {
                    Image(systemName: "gobackward.10")
                  }
                }
                Button {
                  v.command("cycle pause")
                  engine.paused.toggle()
                } label: {
                  Image(systemName: engine.paused ? "play.fill" : "pause.fill")
                }
                if !request.isLive {
                  Button {
                    v.command("seek 10")
                  } label: {
                    Image(systemName: "goforward.10")
                  }
                }
              }.font(.title)
            }.padding().background(.black.opacity(0.4))
          }
        }
      }
    }.overlay(alignment: .topTrailing) {
      if engine.native != nil && engine.note.isEmpty {
        Button {
          dismiss()
        } label: {
          Image(systemName: "xmark.circle.fill").font(.title2).symbolRenderingMode(.hierarchical)
            .padding(10)
        }.accessibilityLabel("Cerrar")
      }
    }.tint(.white).task(id: retry) {
      let defaults = UserDefaults.standard
      if !request.channels.isEmpty && !defaults.bool(forKey: "mpgc.warp") && !defaults.bool(forKey: "mpgc.warp.accepted") {
        askWarp = true
        return
      }
      await engine.play(request, library: library, lang: language)
    }
      .alert("Activar WARP para Ace Stream", isPresented: $askWarp) {
        Button("Aceptar condiciones y usar WARP") {
          UserDefaults.standard.set(true, forKey: "mpgc.warp.accepted")
          retry += 1
        }
        Button("Salir", role: .cancel) { dismiss() }
      } message: {
        Text("Cloudflare recibe tu IP y una clave pública. Condiciones en cloudflare.com/public-resolver-mobile-terms/")
      }
      .alert("No se puede conectar a la VPN", isPresented: $engine.warpFailed) {
        Button("Continuar sin VPN", role: .destructive) {
          engine.directOnce = true
          engine.warpFailed = false
          retry += 1
        }
        Button("Salir", role: .cancel) { dismiss() }
      } message: {
        Text("Sin WARP, los pares podrán ver tu IP. Tu elección solo se aplicará a esta reproducción.")
      }
      .onDisappear {
        engine.close()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
      }
  }
}
