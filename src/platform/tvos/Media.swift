import SwiftUI

// Pure SwiftUI content. UIKit owns the press lifecycle, focus and clipping as these
// regions are reused while a rail scrolls, a source arrives or an episode opens.
private struct Information: View {
    let parts: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(parts[0]).font(.system(size: 27, weight: .medium))
                .lineLimit(1).minimumScaleFactor(0.7)
            HStack(spacing: 32) {
                if !parts[1].isEmpty {
                    Label(parts[1], systemImage: "trophy.fill").foregroundStyle(.yellow)
                }
                if !parts[2].isEmpty {
                    Label(parts[2], systemImage: "globe").foregroundStyle(.secondary)
                }
            }.font(.system(size: 24, weight: .medium))
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct Episode: View {
    let parts: [String]
    let still: UIImage?
    let watched: Bool
    let progress: Double
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                Color.white.opacity(0.08)
                if let still {
                    Image(uiImage: still).resizable().scaledToFill()
                        .opacity(parts[4].isEmpty ? 1 : 0.43)
                }
                LinearGradient(
                    colors: [.clear, .clear, .black.opacity(0.56)],
                    startPoint: .top, endPoint: .bottom)
            }
            .aspectRatio(16 / 9, contentMode: .fit)
            .overlay(alignment: .topLeading) {
                if !parts[3].isEmpty {
                    Text(parts[3]).font(.system(size: 22, weight: .medium))
                        .padding(.horizontal, 16).padding(.vertical, 7)
                        .background(.regularMaterial, in: Capsule()).padding(14)
                }
            }
            .overlay(alignment: .topTrailing) {
                if watched {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 39)).padding(14)
                }
            }
            .overlay(alignment: .bottom) {
                if !watched && (0.01...0.97).contains(progress) {
                    ProgressView(value: progress).tint(.white).padding(16)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                if parts[5] == "1" {
                    RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white, lineWidth: 6)
                }
            }
            .padding(.bottom, 8)
            Text(parts[0]).font(.system(size: 31, weight: .bold)).lineLimit(1)
            if !parts[1].isEmpty {
                Text(parts[1]).font(.system(size: 24, weight: .medium)).foregroundStyle(.secondary).lineLimit(1)
            }
            Text(parts[2]).font(.system(size: 25)).lineSpacing(3).lineLimit(3).opacity(0.8)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct Source: View {
    let parts: [String]
    let selected: Bool
    // The ranker reads ISO codes next to the Spanish names. VoiceOver only needs the names.
    private var description: String {
        parts[1].replacingOccurrences(of: #"(Inglés|Español|Francés|Italiano|Alemán|Japonés|Portugués|Coreano) (ENG|SPA|FRA|ITA|DEU|JPN|POR|KOR)\b"#,
                                      with: "$1", options: .regularExpression)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(parts[0]).font(.system(size: 26, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
            if !parts[1].isEmpty {
                Text(description).font(.system(size: 22)).lineLimit(6).opacity(0.81)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .foregroundStyle(selected ? .black : .white)
    }
}

@MainActor @objc(MPMediaBlock)
final class MediaBlock: UIView {
    private var hosted: (UIView & UIContentView)?
    private var last: [String] = []
    private var artwork: UIImage?
    // UIKit lifts the image inside the focused control, with the original
    // SwiftUI surface retained for clipped cells and Reduce Motion.
    @objc var liftImage: UIImage? { style == MP_VIEW_ARTWORK ? artwork : nil }
    private var style = -1
    private var value = -1.0

    @objc func display(_ kind: Int, parts: [String], artwork image: UIImage?, value amount: Double) {
        guard mp_valid_view(kind, parts.count) != 0 else {
            assertionFailure("Invalid tvOS view snapshot")
            hosted?.removeFromSuperview()
            hosted = nil
            style = -1
            return
        }
        guard style != kind || artwork !== image || amount != value || parts != last else { return }
        style = kind
        last = parts
        artwork = image
        value = amount
        let config = UIHostingConfiguration {
            Group {
                switch kind {
                case MP_VIEW_INFO: Information(parts: parts)
                case MP_VIEW_SYNOPSIS:
                    Text(parts[0]).font(.system(size: 28)).lineSpacing(4).lineLimit(3)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).opacity(0.87)
                case MP_VIEW_EPISODE, MP_VIEW_WATCHED:
                    Episode(parts: parts, still: image, watched: kind == MP_VIEW_WATCHED, progress: amount)
                case MP_VIEW_TABS: BrowseTabs(parts: parts, selection: Int(amount))
                case MP_VIEW_SHELF: ShelfHeading(title: parts[0])
                case MP_VIEW_CAPTION: PosterCaption(parts: parts, progress: amount)
                case MP_VIEW_FILTER: GuideFilter(parts: parts, focused: amount != 0)
                case MP_VIEW_ACTION: MediaAction(parts: parts, hold: amount)
                case MP_VIEW_CREDIT: Credit(name: parts[0].sourceHTML, portrait: image, focused: amount != 0)
                case MP_VIEW_ARTWORK:
                    if let image { Image(uiImage: image).resizable().opacity(amount) }
                case MP_VIEW_SUMMARY: HeroSummary(parts: parts, lines: Int(amount))
                case MP_VIEW_TITLE:
                    Text(parts[0]).font(.system(size: 76, weight: .bold)).lineLimit(2)
                        .minimumScaleFactor(0.72).frame(maxWidth: .infinity, alignment: .leading)
                case MP_VIEW_OPTION_HEADER: OptionHeading(parts: parts)
                case MP_VIEW_PLAYBACK_OPTION: PlaybackOption(parts: parts, artwork: image, selected: amount != 0)
                case MP_VIEW_PROGRAM: GuideTile(parts: parts, background: image, focused: amount != 0, hold: max(0, amount - 1))
                case MP_VIEW_PROFILE: ProfileTile(parts: parts, avatar: image, focus: amount)
                case MP_VIEW_NOTICE: BrowseNotice(parts: parts, loading: amount > 0)
                case MP_VIEW_BACKDROP:
                    if let image { AmbientBackdrop(photo: image) }
                case MP_VIEW_CLOCK: AmbientClock(parts: parts)
                case MP_VIEW_AMBIENT: AmbientTitle(parts: parts, logo: image, trailing: amount != 0)
                case MP_VIEW_LINK: LinkInstructions(parts: parts, code: image)
                case MP_VIEW_QR:
                    if let image { ScanCode(code: image, inset: amount) }
                case MP_VIEW_ACCOUNT: AccountControl(parts: parts, selected: amount != 0)
                case MP_VIEW_RATINGS: Ratings(parts: parts, total: amount)
                case MP_VIEW_REVIEW: Review(parts: parts, focused: amount != 0)
                case MP_VIEW_HEADING:
                    Text(parts[0]).font(.system(size: amount, weight: .semibold)).lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .frame(
                            maxWidth: .infinity, maxHeight: .infinity,
                            alignment: parts[1] == "1" ? .center : .leading)
                case MP_VIEW_SOURCE: Source(parts: parts, selected: amount != 0)
                case MP_VIEW_SOURCE_HINT: SourceHint(parts: parts)
                case MP_VIEW_HELP: HelpPage(parts: parts, step: Int(amount))
                case MP_VIEW_DIAGNOSTIC: DiagnosticStatus(parts: parts, state: Int(amount))
                default: EmptyView()
                }
            }
            .ignoresSafeArea()
            .environment(\.colorScheme, .dark)
        }.margins(.all, 0)
        if let hosted {
            hosted.configuration = config
        } else {
            let view = config.makeContentView()
            view.insetsLayoutMarginsFromSafeArea = false
            view.layoutMargins = .zero
            clipsToBounds = true
            view.frame = bounds
            view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.isUserInteractionEnabled = false
            addSubview(view)
            hosted = view
        }
    }
}

private struct SourceHint: View {
    let parts: [String]
    var body: some View {
        HStack(spacing: 12) {
            Text("OK")
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 40, height: 40)
                .background(.white.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                if !parts[1].isEmpty {
                    Text(parts[1]).font(.system(size: 23, weight: .semibold)).monospacedDigit()
                }
                Text(parts[0]).font(.system(size: 21)).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.76)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct MediaAction: View {
    let parts: [String]
    let hold: Double
    var body: some View {
        let focused = parts[2] == "1"
        HStack(spacing: 12) {
            if !parts[1].isEmpty {
                Image(systemName: parts[1]).font(.system(size: parts[4] == "1" ? 36 : 26, weight: .semibold))
            }
            if !parts[0].isEmpty {
                Text(parts[0]).font(.system(size: 25, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(focused ? Color.black : Color.white)
        .background(
            focused
                ? Color.white
                : parts[3] == "1" ? Color(red: 0.25, green: 0.42, blue: 0.71) : Color(white: 0.24, opacity: 0.88),
            in: Capsule()
        )
        .overlay(alignment: .bottom) {
            if hold > 0 {
                ProgressView(value: min(hold, 1)).progressViewStyle(.linear)
                    .padding(.horizontal, 26).padding(.bottom, 9)
            }
        }
    }
}

private struct Credit: View {
    let name: String
    let portrait: UIImage?
    let focused: Bool
    var body: some View {
        GeometryReader { geo in
            let size = geo.size.width * 124 / 140
            VStack(spacing: size * 0.09) {
                ZStack {
                    Circle().fill(.white.opacity(0.09))
                    if let portrait {
                        Image(uiImage: portrait).resizable().scaledToFill().clipShape(Circle())
                    } else {
                        Image(systemName: "person.fill").font(.title).foregroundStyle(.secondary)
                    }
                }
                .frame(width: size, height: size)
                .overlay(Circle().strokeBorder(.white, lineWidth: focused ? 5 : 0))
                Text(name).font(.system(size: size * 0.19, weight: .semibold))
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.82)
                    .foregroundStyle(.white.opacity(focused ? 1 : 0.88))
            }.frame(maxWidth: .infinity, alignment: .top)
        }
    }
}

private struct HeroSummary: View {
    let parts: [String]
    let lines: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(parts[0]).font(.system(size: 27, weight: .medium)).lineLimit(1).minimumScaleFactor(0.72)
            if !parts[1].isEmpty {
                Text(parts[1]).font(.system(size: 28)).lineSpacing(3).lineLimit(lines)
                    .foregroundStyle(.white.opacity(0.84))
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
