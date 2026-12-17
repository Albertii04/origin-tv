import SwiftUI

// Library filters use the same positions as their tvOS focus targets.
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

struct GuideFilter: View {
    let parts: [String]
    let focused: Bool
    var body: some View {
        ZStack {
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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
    }
}

struct BrowseNotice: View {
    let parts: [String]
    let loading: Bool

    var body: some View {
        VStack(spacing: 16) {
            if loading {
                ProgressView().controlSize(.large)
            } else {
                if !parts[2].isEmpty {
                    Image(systemName: parts[2]).font(.system(size: 42, weight: .medium))
                        .foregroundStyle(.secondary).accessibilityHidden(true)
                }
                Text(parts[0]).font(.system(size: 35, weight: .semibold)).lineLimit(2)
                if !parts[1].isEmpty {
                    Text(parts[1]).font(.system(size: 27)).foregroundStyle(.secondary).lineLimit(3)
                }
            }
        }
        .multilineTextAlignment(.center).minimumScaleFactor(0.75)
        .frame(maxWidth: 1050).frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

struct AmbientClock: View {
    let parts: [String]
    var body: some View {
        VStack(spacing: 6) {
            Text("\(parts[0]):\(parts[1])").font(.system(size: 88)).monospacedDigit()
            Text(parts[2]).font(.system(size: 24)).foregroundStyle(.secondary)
        }.lineLimit(1).minimumScaleFactor(0.8).accessibilityElement(children: .combine)
    }
}

struct AmbientTitle: View {
    let parts: [String]
    let logo: UIImage?
    let trailing: Bool
    var body: some View {
        VStack(alignment: trailing ? .trailing : .leading, spacing: 18) {
            if let logo {
                Image(uiImage: logo).resizable().scaledToFit()
                    .frame(maxWidth: 460, maxHeight: 150, alignment: trailing ? .trailing : .leading)
                    .accessibilityLabel(parts[0])
            } else {
                Text(parts[0]).font(.system(size: 64, weight: .bold)).lineLimit(2).minimumScaleFactor(0.75)
            }
            Text(parts[1]).font(.system(size: 24, weight: .semibold)).foregroundStyle(.secondary)
                .lineLimit(1).minimumScaleFactor(0.75).fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: trailing ? .bottomTrailing : .bottomLeading)
    }
}

struct AmbientBackdrop: View {
    let photo: UIImage
    var body: some View {
        GeometryReader { geo in
            Image(uiImage: photo).resizable().scaledToFill()
                .frame(width: geo.size.width, height: geo.size.height).clipped()
                .overlay {
                    LinearGradient(
                        colors: [.black.opacity(0.18), .black.opacity(0.08), .black.opacity(0.82)],
                        startPoint: .top, endPoint: .bottom)
                    LinearGradient(
                        colors: [.black.opacity(0.4), .clear, .black.opacity(0.18)],
                        startPoint: .leading, endPoint: .trailing)
                }
        }.accessibilityHidden(true)
    }
}
