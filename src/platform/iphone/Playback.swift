import AVKit
import SwiftUI

struct Playback: Identifiable {
  let id = UUID()
  var name: String
  var choices: [Choice] = []
  var channels: [String] = []
  var film: Film?
  var episode = ""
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
  var torrent = ""
  var started = false
  var fallback = false
  func close() {
    native?.pause()
    native = nil
    surface?.stop()
    surface = nil
    if let ace {
      mpgc_ace_stop(ace)
      self.ace = nil
    }
    if !torrent.isEmpty {
      sbe_get().pointee.remove(torrent)
      torrent = ""
    }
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
        if let h = mpgc_ace_start(ids[next], key) { pending.append((h, key, Date())) }
        next += 1
      }
      note = "Comprobando señales · \(next) de \(ids.count)"
      for i in pending.indices.reversed() {
        let (handle, key, date) = pending[i]
        let status = mpgc_ace_status(handle)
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
  func resolve(_ c: Choice) async throws -> URL? {
    if c.hash.isEmpty { return URL(string: c.address) }
    let api = sbe_get().pointee
    if !started {
      let base = URL.cachesDirectory.appending(path: "MPGC")
      let files = base.appending(path: "video")
      try FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
      guard
        api.start(base.path, files.path, 600 * 1024 * 1024, 0, 32 * 1024 * 1024, 8 * 1024 * 1024)
          == 0
      else { return nil }
      started = true
    }
    var magnet = "magnet:?xt=urn:btih:" + c.hash
    for t in c.trackers {
      magnet += "&tr=" + (t.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")
    }
    guard api.open(magnet, c.hash) == 0 else { return nil }
    torrent = c.hash
    var index = c.index
    for _ in 0..<90 {
      try await Task.sleep(for: .milliseconds(300))
      if index == nil {
        var files = [sbe_file](repeating: sbe_file(), count: 512)
        let n = api.files(c.hash, &files, 512)
        if n == -2 { return nil }
        if n <= 0 { continue }
        index = files.prefix(Int(n)).indices.max { files[$0].size < files[$1].size }
      }
      guard let index, let file = UInt32(exactly: index) else { return nil }
      var url = [CChar](repeating: 0, count: 2048)
      let result = api.stream(c.hash, file, &url, 2048)
      if result < 0 { return nil }
      if result == 1 { return URL(string: String(cString: url)) }
    }
    return nil
  }
  func play(_ request: Playback, library: Library, lang: String) async {
    let session = AVAudioSession.sharedInstance()
    try? session.setCategory(.playback, mode: .moviePlayback)
    try? session.setActive(true)
    let key = library.account + request.episode + ".time"
    let resume = request.film == nil ? 0 : UserDefaults.standard.double(forKey: key)
    var choices = request.choices
    if !request.channels.isEmpty {
      guard let url = try? await live(request.channels), let c = Choice(local: url) else {
        note = "Ninguna señal ha avanzado. Prueba más tarde."
        return
      }
      choices = [c]
    }
    for (i, c) in choices.enumerated() {
      if Task.isCancelled { return }
      note = "Conectando · \(i+1) de \(choices.count)"
      guard let url = try? await resolve(c), !Task.isCancelled else {
        close()
        continue
      }
      let compatible = ["m3u8", "mp4", "m4v", "mov"].contains(url.pathExtension.lowercased())
      if compatible {
        let player = AVPlayer(url: url)
        native = player
        if resume > 0 { await player.seek(to: CMTime(seconds: resume, preferredTimescale: 600)) }
        player.play()
      } else {
        let v = PhoneSurface()
        v.open(url, resume: resume, language: lang == "es" ? "spa,es" : "eng,en")
        surface = v
      }
      var last = 0.0
      var stuck = 0
      var playing = false
      while !Task.isCancelled {
        do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
        if let native {
          if native.currentItem?.status == .failed { break }
          time = native.currentTime().seconds
          duration = native.currentItem?.duration.seconds ?? 0
          paused = native.timeControlStatus == .paused
        } else if let surface {
          if surface.number("finished") > 0 { break }
          time = surface.number("time-pos")
          duration = surface.number("duration")
          if tracks.isEmpty {
            let count = Int(surface.number("track-list/count"))
            tracks = (0..<min(count, 100)).compactMap { j in
              let prefix = "track-list/\(j)/"
              let type = surface.text(prefix + "type") ?? ""
              guard type == "audio" || type == "sub" else { return nil }
              let title = [surface.text(prefix + "lang"), surface.text(prefix + "title")].compactMap
              { $0 }.joined(separator: " ")
              return (Int(surface.number(prefix + "id")), type, title)
            }
          }
        } else {
          return
        }
        if !time.isFinite { time = 0 }
        if !duration.isFinite { duration = 0 }
        if time > last && time > 0 {
          stuck = 0
          if !playing, let film = request.film { library.played(film, request.episode) }
          playing = true
          note = ""
          if request.film != nil {
            UserDefaults.standard.set(duration > 0 && time > duration - 15 ? 0 : time, forKey: key)
          }
        } else if !paused || !playing {
          stuck += 1
        }
        last = time
        if stuck > 44 { break }
      }
      close()
      if playing {
        note = "Reproducción finalizada"
        return
      }
    }
    note = "No se ha podido reproducir. Prueba otra señal."
  }
}
extension Choice {
  init?(local url: URL) {
    guard url.host == "127.0.0.1" else { return nil }
    self.init(loopback: url)
  }
}
struct Watch: View {
  let request: Playback
  @EnvironmentObject var library: Library
  @Environment(\.dismiss) var dismiss
  @AppStorage("language") var language = "es"
  @StateObject private var engine = Session()
  @State private var controls = true
  var body: some View {
    ZStack {
      Color.black.ignoresSafeArea()
      if let av = engine.native { VideoPlayer(player: av).ignoresSafeArea() }
      if let surface = engine.surface {
        CompatibilityVideo(view: surface).ignoresSafeArea().onTapGesture { controls.toggle() }
      }
      if !engine.note.isEmpty {
        Text(engine.note).multilineTextAlignment(.center).padding().background(
          .ultraThinMaterial, in: .rect(cornerRadius: 18))
      }
      if controls || engine.surface == nil {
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
                ForEach(engine.tracks.indices, id: \.self) { i in
                  let t = engine.tracks[i]
                  Button((t.1 == "audio" ? "Audio " : "Subtítulos ") + t.2 + " · \(t.0)") {
                    v.command("set " + (t.1 == "audio" ? "aid" : "sid") + " \(t.0)")
                  }
                }
                Button("Sin subtítulos") { v.command("set sid no") }
              } label: {
                Image(systemName: "captions.bubble").font(.title2)
              }
            }
          }.padding().background(.black.opacity(0.38))
          Spacer()
          if let v = engine.surface {
            VStack {
              if engine.duration > 0 {
                Slider(
                  value: Binding(
                    get: { min(engine.duration, max(0, engine.time)) },
                    set: { v.command("seek \($0) absolute") }), in: 0...engine.duration
                ).accessibilityLabel("Posición")
              }
              HStack(spacing: 45) {
                Button {
                  v.command("seek -10")
                } label: {
                  Image(systemName: "gobackward.10")
                }
                Button {
                  v.command("cycle pause")
                  engine.paused.toggle()
                } label: {
                  Image(systemName: engine.paused ? "play.fill" : "pause.fill")
                }
                Button {
                  v.command("seek 10")
                } label: {
                  Image(systemName: "goforward.10")
                }
              }.font(.title)
            }.padding().background(.black.opacity(0.4))
          }
        }
      }
    }.tint(.white).task { await engine.play(request, library: library, lang: language) }
      .onDisappear {
        engine.close()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
      }
  }
}
