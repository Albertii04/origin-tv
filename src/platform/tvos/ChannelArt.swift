import SwiftUI

struct ChannelLogo {
  let key: String
  var url: String {
    let n = String(key.reversed().prefix(while: { $0.isNumber }).reversed())
    let suffix = n.isEmpty || n == "1" ? "" : "-" + n
    if key == "Vinx.TV" { return "https://i.ibb.co/TMmFmT4B/vinx-bug.png" }
    if key == "Futsalmafer.tv" {
      return "https://graph.facebook.com/futsalmafer.tv/picture?width=200&height=200"
    }
    var file = ""
    if key.hasPrefix("bein") {
      let digit = key.dropFirst(4).prefix(while: { $0.isNumber })
      file =
        digit.isEmpty
        ? "world-middle-east/bein-sports/bein-sports-mea"
        : "world-middle-east/bein-sports/bein-sports-\(digit)-hz-mea"
    } else if key.hasPrefix("DAZN F1") {
      file = "spain/dazn-f1-es"
    } else if key.hasPrefix("DAZN") {
      file = "spain/dazn-\(n)-es"
    } else if key.hasPrefix("dazn-laliga") {
      file = "spain/dazn-laliga\(suffix)-es"
    } else if key.hasPrefix("eventos") {
      file = "spain/dazn-es"
    } else if key.hasPrefix("hypermotion") {
      file = "spain/laliga-tv-hypermotion\(suffix)-es"
    } else if key.hasPrefix("movistar-liga-") {
      file = "spain/liga-de-campeones\(n == "2" ? "" : suffix)-por-movistar-plus-es"
    } else if key.hasPrefix("movistar-laliga") {
      file = "spain/laliga-tv\(suffix)-por-movistar-plus-es"
    } else if key.hasPrefix("deportes") {
      file = "spain/deportes\(suffix)-por-movistar-plus-es"
    } else if key.hasPrefix("vamos") {
      file = "spain/vamos-por-movistar-plus-es"
    } else if key.hasPrefix("plus") {
      file = "spain/movistar-plus-es"
    } else {
      file =
        [
          "TDP.TV": "spain/tdp-es", "E3.TV": "spain/esport-3-es", "Horse.TV": "spain/horse-tv-es",
          "Nautical_Channel.TV": "spain/nautical-channel-es", "RMTV.TV": "spain/real-madrid-tv-es",
          "Top_Barça.TV": "spain/barca-tv-es", "ETBD.TV": "spain/etb-basque-es",
        ][key] ?? ""
    }
    return file.isEmpty
      ? "" : "https://raw.githubusercontent.com/tv-logo/tv-logos/main/countries/\(file).png"
  }

}

struct SportsMark: View {
  let address: String
  let fallback: String
  private static let images: NSCache<NSString, UIImage> = {
    let cache = NSCache<NSString, UIImage>()
    cache.totalCostLimit = 12 * 1024 * 1024
    return cache
  }()
  @State private var loaded: (String, UIImage)?
  var body: some View {
    Group {
      if let image = loaded, image.0 == address {
        Image(uiImage: image.1).resizable().scaledToFit()
      } else {
        Text(fallback).font(.system(size: 25, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.5)
      }
    }
    .task(id: address) {
      guard let url = URL(string: address), url.scheme == "https",
        [
          "a.espncdn.com", "assets.laliga.com", "img.uefa.com", "static.futbolenlatv.com",
          "raw.githubusercontent.com", "i.ibb.co", "graph.facebook.com",
        ].contains(url.host ?? "")
      else { return }
      if let cached = Self.images.object(forKey: address as NSString) {
        loaded = (address, cached)
        return
      }
      guard let (data, response) = try? await URLSession.shared.data(from: url),
        (response as? HTTPURLResponse)?.statusCode == 200, data.count < 2_500_000,
        let photo = UIImage(data: data), !Task.isCancelled
      else { return }
      let image = photo.preparingThumbnail(of: CGSize(width: 360, height: 360)) ?? photo
      Self.images.setObject(
        image, forKey: address as NSString, cost: Int(image.size.width * image.size.height * 4))
      loaded = (address, image)
    }
    .accessibilityHidden(true)
  }
}

// Same artwork and relative layout on the phone and television.
struct ChannelArt: View {
  let key: String
  let name: String
  var focused = false
  static func supports(_ key: String) -> Bool {
    key.hasPrefix("movistar-liga-campeones") || key.hasPrefix("hypermotion")
  }
  var body: some View {
    GeometryReader { proxy in
      let w = proxy.size.width
      let h = proxy.size.height
      let ucl = key.hasPrefix("movistar-liga-campeones")
      let d = h * (ucl ? 1.46 : 1.92)
      let x = w * (ucl ? 1.17 : 1.36) - d / 2
      let edge = ucl ? Color.blue : Color.teal
      let number = String(key.reversed().prefix(while: { $0.isNumber }).reversed())
      ZStack {
        LinearGradient(
          colors: ucl
            ? [
              Color(red: 0.02, green: 0.04, blue: 0.16), Color(red: 0.065, green: 0.1, blue: 0.43),
            ]
            : [Color(red: 0.015, green: 0.08, blue: 0.15), Color(red: 0, green: 0.25, blue: 0.29)],
          startPoint: .topLeading, endPoint: .bottomTrailing)
        RadialGradient(
          colors: [edge.opacity(0.55), .clear], center: .init(x: 0.9, y: 0.22),
          startRadius: 0, endRadius: w * 0.63)
        if ucl {
          Color(red: 0.63, green: 0.83, blue: 1).opacity(0.44)
            .frame(width: d, height: d)
            .mask {
              SportsMark(
                address: "https://a.espncdn.com/i/leaguelogos/soccer/500/2.png", fallback: ""
              )
              .frame(width: d, height: d).offset(y: d * 0.247).scaleEffect(2.24)
            }.clipShape(Circle()).rotationEffect(.degrees(-18)).position(x: x, y: h / 2)
        }
        Circle().stroke(Color.cyan.opacity(0.95), lineWidth: max(0.8, h * 0.009))
          .shadow(color: edge, radius: h * 0.025).shadow(color: edge, radius: h * 0.065)
          .frame(width: d, height: d).position(x: x, y: h / 2)
        SportsMark(address: ChannelLogo(key: key).url, fallback: name)
          .frame(width: w * (ucl ? 0.58 : 0.66), height: h * 0.69)
          .shadow(color: .black.opacity(0.35), radius: 5, y: 3)
          .position(x: w * (ucl ? 0.34 : 0.39), y: h * (focused ? 0.415 : 0.5))
        // The second Champions channel uses the unnumbered network logo.
        if ucl && number == "2" {
          Text("2").font(.system(size: h * 0.15, weight: .bold)).foregroundStyle(.white)
            .frame(width: h * 0.25, height: h * 0.25).background(.black.opacity(0.56), in: Circle())
            .position(x: w * 0.91, y: h * 0.19)
        }
        if focused {
          Text("Mantén pulsado para elegir señal").font(.system(size: h * 0.087, weight: .medium))
            .foregroundStyle(.white).shadow(radius: 3).position(x: w / 2, y: h * 0.86)
        }
      }
    }.clipped().accessibilityElement(children: .ignore).accessibilityLabel(name)
  }
}
