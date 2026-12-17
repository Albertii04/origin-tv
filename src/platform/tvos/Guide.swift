import SwiftUI

struct GuideTile: View {
    let parts: [String]
    let background: UIImage?
    let focused: Bool
    private var hero: Bool { parts[0] == "1" }
    private var playable: Bool { parts[1] != "0" }
    private var accent: Color { parts[2] == "1" ? .mint : Color(red: 0.67, green: 0.79, blue: 1) }
    private var progress: Double { Double(parts[3]) ?? -1 }

    @ViewBuilder private var bar: some View {
        if progress >= 0 {
            ProgressView(value: progress).progressViewStyle(.linear).tint(accent)
        }
    }

    private var feature: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(spacing: 14) {
                Circle().fill(progress >= 0 ? .red : accent).frame(width: 16, height: 16)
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
            if let background { Image(uiImage: background).resizable() }
            if hero { feature } else { programme }
        }
        .foregroundStyle(.white)
        .clipShape(shape)
        .overlay { if focused { shape.strokeBorder(.white, lineWidth: 6) } }
    }
}
