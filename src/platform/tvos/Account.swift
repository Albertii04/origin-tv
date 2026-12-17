import SwiftUI

struct ProfileTile: View {
    let parts: [String]
    let avatar: UIImage?
    let focus: Double

    var body: some View {
        let color = UInt32(parts[1]) ?? 0
        let fill = Color(
            red: Double(color >> 16 & 255) / 255,
            green: Double(color >> 8 & 255) / 255,
            blue: Double(color & 255) / 255)
        let adding = parts[3] == "1"
        GeometryReader { geo in
            let side = geo.size.width - 40
            let shape = RoundedRectangle(cornerRadius: side * 0.14, style: .continuous)
            VStack(spacing: 9) {
                ZStack {
                    if adding {
                        Image(systemName: "plus").font(.system(size: side * 0.34))
                    } else if let avatar {
                        Image(uiImage: avatar).resizable()
                    } else {
                        fill
                        Text(parts[0].prefix(1).uppercased()).font(.system(size: side * 0.46, weight: .semibold))
                    }
                }
                .frame(width: side, height: side)
                .clipShape(shape)
                .overlay(shape.strokeBorder(.white, lineWidth: adding ? 2 + 3 * focus : 5 * focus))
                .scaleEffect(1 + 0.10 * focus).padding(.bottom, 25)
                Text(parts[0]).font(.system(size: 32, weight: .medium)).lineLimit(1).minimumScaleFactor(0.65)
                if !parts[2].isEmpty {
                    Label(parts[2], systemImage: "lock.fill").font(.system(size: 22))
                }
            }
            .padding(.top, 14)
            .frame(width: geo.size.width).foregroundStyle(.white.opacity(0.65 + 0.35 * focus))
        }
    }
}

struct AccountControl: View {
    let parts: [String]
    let selected: Bool
    var body: some View {
        let field = parts[1] == "field"
        Text(parts[0]).font(.system(size: field ? 28 : 33, weight: field ? .regular : .semibold))
            .lineLimit(1).minimumScaleFactor(0.75)
            .opacity(parts[2] == "1" ? 0.7 : 1)
            .padding(.horizontal, field ? 26 : 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: field ? .leading : .center)
            .foregroundStyle(selected ? .black : .white)
            .background(
                selected ? .white : .white.opacity(0.13),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct ScanCode: View {
    let code: UIImage
    let inset: Double
    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            Image(uiImage: code).renderingMode(.template).resizable().interpolation(.none)
                .foregroundStyle(.black).padding(side * inset)
                .background(.white, in: RoundedRectangle(cornerRadius: side * 0.06))
        }.accessibilityHidden(true)
    }
}

struct LinkInstructions: View {
    let parts: [String]
    let code: UIImage?
    var body: some View {
        VStack(spacing: 0) {
            Text(parts[0]).font(.system(size: 40, weight: .bold)).accessibilityAddTraits(.isHeader)
            Text(parts[1]).font(.system(size: 24)).foregroundStyle(.secondary).padding(.top, 10)
            Group {
                if let code {
                    ScanCode(code: code, inset: 0.065)
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }.frame(width: 300, height: 300).padding(.top, 26)
            Text(parts[2]).font(.system(size: 46, weight: .bold, design: .monospaced))
                .tracking(7).padding(.top, 20).privacySensitive()
                .accessibilityLabel(parts[2].map(String.init).joined(separator: " "))
            Text(parts[3]).font(.system(size: 24)).foregroundStyle(.secondary)
                .lineLimit(6).padding(.top, 14)
        }.multilineTextAlignment(.center).lineLimit(1).minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}
