import SwiftUI

struct GuideTile: View {
    let parts: [String]
    let background: UIImage?
    let focused: Bool
    let hold: Double
    private var hero: Bool { parts[0] == "1" }
    private var playable: Bool { parts[1] != "0" }
    private var accent: Color { parts[2] == "1" ? .mint : Color(red: 0.67, green: 0.79, blue: 1) }
    private var progress: Double { Double(parts[3]) ?? -1 }

    private var competition: String { parts[10] }
    private var key: String { parts[13] }
    private var channel: Bool { !key.isEmpty && !hero }
    private var championship: String {
        if key.hasPrefix("movistar-liga-campeones") { return "2" }
        if key.hasPrefix("hypermotion") { return "107" }
        if key.hasPrefix("movistar-laliga") || key.hasPrefix("dazn-laliga") { return "15" }
        switch competition {
        case "Copa del Rey": return "80"
        case "Champions": return "2"
        case "LaLiga": return "15"
        case "Europa League": return "2310"
        case "Conference League": return "20296"
        case "Premier League": return "23"
        case "Serie A": return "12"
        case "Bundesliga": return "10"
        case "Ligue 1": return "9"
        case "LaLiga Hypermotion": return "107"
        default: return ""
        }
    }
    private var logo: String {
        let n = String(key.reversed().prefix(while: { $0.isNumber }).reversed())
        let suffix = n.isEmpty || n == "1" ? "" : "-" + n
        if key == "Vinx.TV" { return "https://i.ibb.co/TMmFmT4B/vinx-bug.png" }
        if key == "Futsalmafer.tv" { return "https://graph.facebook.com/futsalmafer.tv/picture?width=200&height=200" }
        var file = ""
        if key.hasPrefix("bein") {
            let digit = key.dropFirst(4).prefix(while: { $0.isNumber })
            file = digit.isEmpty ? "world-middle-east/bein-sports/bein-sports-mea" : "world-middle-east/bein-sports/bein-sports-\(digit)-hz-mea"
        } else if key.hasPrefix("DAZN F1") { file = "spain/dazn-f1-es" }
        else if key.hasPrefix("DAZN") { file = "spain/dazn-\(n)-es" }
        else if key.hasPrefix("dazn-laliga") { file = "spain/dazn-laliga\(suffix)-es" }
        else if key.hasPrefix("eventos") { file = "spain/dazn-es" }
        else if key.hasPrefix("hypermotion") { file = "spain/laliga-tv-hypermotion\(suffix)-es" }
        else if key.hasPrefix("movistar-liga-") { file = "spain/liga-de-campeones\(n == "2" ? "" : suffix)-por-movistar-plus-es" }
        else if key.hasPrefix("movistar-laliga") { file = "spain/laliga-tv\(suffix)-por-movistar-plus-es" }
        else if key.hasPrefix("deportes") { file = "spain/deportes\(suffix)-por-movistar-plus-es" }
        else if key.hasPrefix("vamos") { file = "spain/vamos-por-movistar-plus-es" }
        else if key.hasPrefix("plus") { file = "spain/movistar-plus-es" }
        else {
            file = ["TDP.TV":"spain/tdp-es", "E3.TV":"spain/esport-3-es", "Horse.TV":"spain/horse-tv-es",
                    "Nautical_Channel.TV":"spain/nautical-channel-es", "RMTV.TV":"spain/real-madrid-tv-es",
                    "Top_Barça.TV":"spain/barca-tv-es", "ETBD.TV":"spain/etb-basque-es"][key] ?? ""
        }
        return file.isEmpty ? "" : "https://raw.githubusercontent.com/tv-logo/tv-logos/main/countries/\(file).png"
    }

    private var tint: Color {
        if competition == "Copa del Rey" { return Color(red: 0.94, green: 0.13, blue: 0.24) }
        if competition == "Champions" || key.contains("campeones") { return .blue }
        if !competition.isEmpty || key == "TDP.TV" { return .orange }
        if key.hasPrefix("bein") { return .purple }
        if key.hasPrefix("DAZN") || key.hasPrefix("dazn") || key.hasPrefix("eventos") {
            return Color(red: 0.88, green: 1, blue: 0.1)
        }
        return .mint
    }
    private var leagueArt: some View {
        GeometryReader { geo in
            let side = geo.size.height * (hero ? 1.2 : 1.06)
            let ball = championship == "2"
            let x = geo.size.width * (hero ? 0.79 : 0.88)
            let y = geo.size.height * 0.45
            RadialGradient(colors: [tint.opacity(0.52), .clear], center: .center,
                           startRadius: 0, endRadius: side * 0.8)
                .frame(width: side * 2, height: side * 2).position(x: x, y: y)
            // The starball occupies the upper half of the Champions League lockup.
            Color.white.opacity(focused ? 0.26 : 0.18)
                .frame(width: side, height: side)
                .mask {
                    SportsMark(address: "https://a.espncdn.com/i/leaguelogos/soccer/500/\(championship).png", fallback: "")
                        .frame(width: side, height: side)
                        .offset(y: ball ? side * 0.25 : 0)
                        .scaleEffect(ball ? 2 : 1)
                }
                .rotationEffect(.degrees(-14))
                .position(x: x, y: y)
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
    private var stadium: some View {
        ZStack {
            Color(red: 0.025, green: 0.045, blue: 0.104)
            LinearGradient(colors: [tint.opacity(0.06), tint.opacity(0.28)], startPoint: .bottomLeading, endPoint: .topTrailing)
            GeometryReader { geo in
                let h = geo.size.height
                let w = geo.size.width
                ForEach(0..<5, id: \.self) { i in
                    Capsule().fill(tint.opacity(0.065 + 0.02 * Double(i)))
                        .frame(width: w * 0.085, height: h * 2)
                        .rotationEffect(.degrees(32))
                        .position(x: w * (0.50 + CGFloat(i) * 0.145), y: h / 2)
                }
            }
            if !championship.isEmpty { leagueArt }
            if !competition.isEmpty {
                HStack(spacing: hero ? 38 : 14) {
                    crest(parts[11], 0)
                    Image(systemName: "bolt.fill").foregroundStyle(tint).font(.system(size: hero ? 42 : 18))
                    crest(parts[12], 1)
                }
                .frame(maxWidth: .infinity, alignment: hero ? .trailing : .center)
                .padding(.trailing, hero ? 126 : 0).offset(y: hero ? 0 : -3)
            }
        }.clipped()
    }
    private func crest(_ url: String, _ index: Int) -> some View {
        let teams = parts[5].components(separatedBy: " – ")
        let size: CGFloat = hero ? 219 : 72
        return SportsMark(address: url, fallback: String(teams[teams.indices.contains(index) ? index : 0].prefix(3)).uppercased())
            .frame(width: size * 0.74, height: size * 0.74)
            .foregroundStyle(.black).frame(width: size, height: size)
            .background(.white, in: Circle()).shadow(color: .black.opacity(0.30), radius: 8, y: 5)
    }
    private var emblem: some View {
        SportsMark(address: championship.isEmpty ? "" : "https://a.espncdn.com/i/leaguelogos/soccer/500/\(championship).png", fallback: competition == "NBA" ? "🏀" : "⚽")
            .padding(hero ? 7 : 4).frame(width: hero ? 60 : 34, height: hero ? 60 : 34)
            .background(.white, in: RoundedRectangle(cornerRadius: hero ? 13 : 8))
    }
    private var match: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                emblem
                Text(competition).font(.system(size: 20, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.65)
                Spacer()
                Text(parts[14] == "1" ? "● DIRECTO" : parts[4]).font(.system(size: 17, weight: .bold))
                    .foregroundStyle(parts[14] == "1" ? .white : .white.opacity(0.92))
            }
            Spacer()
            Text(parts[5]).font(.system(size: 22, weight: .bold)).lineLimit(1).minimumScaleFactor(0.65)
            Text(parts[6]).font(.system(size: 17, weight: .medium)).foregroundStyle(.white.opacity(0.8)).lineLimit(1)
        }.padding(.horizontal, 17).padding(.vertical, 11)
    }
    private var station: some View {
        VStack(spacing: 4) {
            SportsMark(address: logo, fallback: parts[5]).frame(width: 230, height: 97)
                .shadow(color: .black.opacity(0.42), radius: 8, y: 4)
            Text(parts[5]).font(.system(size: 22, weight: .bold)).lineLimit(1)
            if focused || !parts[6].isEmpty {
                Text(focused ? "Mantén pulsado para elegir señal" : parts[6])
                    .font(.system(size: 17, weight: .medium)).foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
        }.padding(.horizontal, 21)
    }
    @ViewBuilder private var bar: some View {
        if progress >= 0 {
            ProgressView(value: progress).progressViewStyle(.linear).tint(accent)
        }
    }

    private var feature: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(spacing: 14) {
                if !competition.isEmpty { emblem }
                else { Circle().fill(progress >= 0 ? .red : accent).frame(width: 16, height: 16) }
                Text(parts[4]).font(.system(size: 26, weight: .semibold)).foregroundStyle(accent)
            }
            Text(parts[5]).font(.system(size: 58, weight: .bold)).lineLimit(1).minimumScaleFactor(0.65)
            Text(parts[6]).font(.system(size: 27)).foregroundStyle(.white.opacity(0.85)).lineLimit(3)
            Spacer(minLength: 0)
            if playable {
                HStack(spacing: 36) {
                    Label(parts[1] == "2" ? "Ver ficha" : "Ver ahora", systemImage: parts[1] == "2" ? "info.circle" : "play.fill").font(.system(size: 27, weight: .semibold))
                        .frame(width: 214, height: 65).foregroundStyle(focused ? Color.black : Color.white)
                        .background(focused ? .white : .white.opacity(0.15), in: Capsule())
                    bar.frame(width: 287)
                    Text(parts[7]).font(.system(size: 25))
                }
            }
        }
        .frame(width: 935, alignment: .leading)
        .padding(.leading, 56).padding(.vertical, 46)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .overlay(alignment: .bottomTrailing) {
            HStack(spacing: 12) {
                ForEach(0..<(Int(parts[9]) ?? 0), id: \.self) { i in
                    Circle().fill(.white.opacity(Int(parts[8]) == i ? 1 : 0.44)).frame(width: 12, height: 12)
                }
            }.padding(36)
        }
    }

    private var programme: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(parts[4]).font(.system(size: 20, weight: .semibold)).foregroundStyle(accent).lineLimit(1)
            Text(parts[5]).font(.system(size: 26, weight: .bold)).lineLimit(2)
            Spacer(minLength: 0)
            Text(parts[6]).font(.system(size: 22)).lineLimit(1).foregroundStyle(.white.opacity(0.82))
            bar
        }.frame(width: 277, alignment: .leading).padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: hero ? 32 : 22, style: .continuous)
        ZStack {
            if !competition.isEmpty || !key.isEmpty { stadium }
            else if let background { Image(uiImage: background).resizable() }
            if hero { feature }
            else if channel { station }
            else if !competition.isEmpty { match }
            else { programme }
        }
        .overlay(alignment: .bottom) {
            if focused && hold > 0 {
                ProgressView(value: min(hold, 1)).progressViewStyle(.linear)
                    .tint(.white).frame(width: hero ? 340 : 215).padding(.bottom, 10)
                    .accessibilityLabel("Elegir señal")
            }
        }
        .foregroundStyle(.white)
        .clipShape(shape)
        .overlay { if focused { shape.strokeBorder(.white, lineWidth: 6) } }
    }
}

private struct SportsMark: View {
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
                  ["a.espncdn.com","assets.laliga.com","img.uefa.com","static.futbolenlatv.com","raw.githubusercontent.com","i.ibb.co","graph.facebook.com"].contains(url.host ?? "") else { return }
            if let cached = Self.images.object(forKey: address as NSString) { loaded = (address, cached); return }
            guard let (data, response) = try? await URLSession.shared.data(from: url),
                  (response as? HTTPURLResponse)?.statusCode == 200, data.count < 2500000,
                  let photo = UIImage(data: data), !Task.isCancelled else { return }
            let image = photo.preparingThumbnail(of: CGSize(width: 360, height: 360)) ?? photo
            Self.images.setObject(image, forKey: address as NSString, cost: Int(image.size.width * image.size.height * 4))
            loaded = (address, image)
        }
        .accessibilityHidden(true)
    }
}
