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
                LinearGradient(colors: [.clear, .clear, .black.opacity(0.56)],
                               startPoint: .top, endPoint: .bottom)
            }
            .aspectRatio(16/9, contentMode: .fit)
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
                if !watched && (0.01 ... 0.97).contains(progress) {
                    ProgressView(value: progress).tint(.white).padding(16)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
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
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(parts[0]).font(.system(size: 26, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
            if !parts[1].isEmpty {
                Text(parts[1]).font(.system(size: 22)).lineLimit(6).opacity(0.81)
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
    private var style = -1
    private var value = -1.0

    @objc func display(_ kind: Int, parts: [String], artwork image: UIImage?, value amount: Double) {
        guard style != kind || artwork !== image || amount != value || parts != last else { return }
        style = kind
        last = parts
        artwork = image
        value = amount
        let config = UIHostingConfiguration {
            Group {
                switch kind {
                case 0: Information(parts: parts)
                case 1:
                    Text(parts[0]).font(.system(size: 28)).lineSpacing(4).lineLimit(3)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).opacity(0.87)
                case 2, 3: Episode(parts: parts, still: image, watched: kind == 3, progress: amount)
                default: Source(parts: parts, selected: amount != 0)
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
