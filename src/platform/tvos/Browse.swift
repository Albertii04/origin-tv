import SwiftUI

// The same tab strip presents the main destinations and the provider actions.
// Widths are shared with the tvOS focus guides, including localized labels.
struct BrowseTabs: View {
    let parts: [String]
    let selection: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Tab: Identifiable {
        let id: Int
        let title: String
        let symbol: String
        let x, width: CGFloat
        let current: Bool
    }

    private var tabs: [Tab] {
        stride(from: 0, to: parts.count, by: 5).map { i in
            Tab(
                id: i / 5, title: parts[i], symbol: parts[i + 1],
                x: CGFloat(Double(parts[i + 2]) ?? 0), width: CGFloat(Double(parts[i + 3]) ?? 0),
                current: parts[i + 4] == "1")
        }
    }

    var body: some View {
        GeometryReader { bounds in
            let items = tabs
            let scale = bounds.size.width / 1920
            let active = items.first { $0.id == selection } ?? items.first { $0.current }
            ZStack(alignment: .topLeading) {
                if let active {
                    Capsule().fill(.white.opacity(selection < 0 ? 0.18 : 1))
                        .frame(width: active.width * scale, height: bounds.size.height)
                        .offset(x: active.x * scale)
                        .animation(reduceMotion ? nil : .smooth(duration: 0.22), value: active.id)
                }
                ForEach(items) { tab in
                    HStack(spacing: 10) {
                        if !tab.symbol.isEmpty { Image(systemName: tab.symbol) }
                        if !tab.title.isEmpty { Text(tab.title).lineLimit(1).minimumScaleFactor(0.7) }
                    }
                    .font(.system(size: 28 * scale, weight: .medium))
                    .foregroundStyle(selection == tab.id ? Color.black : Color.white)
                    .padding(.horizontal, 12 * scale)
                    .frame(width: tab.width * scale, height: bounds.size.height)
                    .offset(x: tab.x * scale)
                }
            }
            .environment(\.layoutDirection, .leftToRight)
        }
    }
}

struct ShelfHeading: View {
    let title: String
    var body: some View {
        Text(title).font(.system(size: 31, weight: .semibold)).lineLimit(1)
            .foregroundStyle(.white.opacity(0.93))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

struct PosterCaption: View {
    let parts: [String]
    let progress: Double
    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(colors: [.clear, .black.opacity(0.84)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 6) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(parts[0]).font(.system(size: 26, weight: .semibold)).fixedSize()
                        Spacer(minLength: 0)
                        Text(parts[1]).font(.system(size: 22)).opacity(0.84).fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(parts[0]).font(.system(size: 26, weight: .semibold))
                        if !parts[1].isEmpty {
                            Text(parts[1]).font(.system(size: 22)).opacity(0.84).layoutPriority(1)
                        }
                    }
                }.lineLimit(1)
                if progress > 0 {
                    ProgressView(value: min(progress, 1)).progressViewStyle(.linear).tint(.white).frame(
                        maxWidth: .infinity)
                }
            }.foregroundStyle(.white).padding(.horizontal, 15).padding(.bottom, 14)
        }.clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct ProviderTile: View {
    let parts: [String]
    let artwork: UIImage?
    let focused: Bool
    var body: some View {
        ZStack {
            if let artwork {
                Image(uiImage: artwork).resizable().scaledToFill()
            } else {
                Color(white: focused ? 0.96 : 0.16)
                Text(parts[0]).font(.system(size: 26, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.72).padding(.horizontal, 12)
                    .foregroundStyle(focused ? Color.black : Color.white)
                if parts[1] == "1" {
                    VStack {
                        Spacer()
                        Capsule().fill(focused ? Color.blue : Color.cyan).frame(width: 52, height: 5)
                    }.padding(.bottom, 6)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
        .overlay {
            if artwork != nil && focused {
                RoundedRectangle(cornerRadius: 19, style: .continuous).strokeBorder(.white, lineWidth: 5)
            }
        }
    }
}
