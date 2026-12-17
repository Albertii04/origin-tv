import SwiftUI

struct OptionHeading: View {
    let parts: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(parts[0]).font(.system(size: 38, weight: .bold)).minimumScaleFactor(0.6)
            if !parts[1].isEmpty {
                Text(parts[1]).font(.system(size: 25, weight: .medium)).foregroundStyle(.secondary)
            }
        }
        .lineLimit(1).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityAddTraits(.isHeader)
    }
}

struct PlaybackOption: View {
    let parts: [String]
    let artwork: UIImage?
    let selected: Bool

    var body: some View {
        let horizontal = parts[3] == "1"
        VStack(alignment: horizontal ? .center : .leading, spacing: 7) {
            if let artwork {
                Image(uiImage: artwork).resizable().aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            HStack(spacing: 10) {
                if parts[2] == "1" { Image(systemName: "checkmark.circle.fill").font(.system(size: 21)) }
                Text(parts[0]).font(.system(size: parts[4] == "1" ? 23 : 26, weight: .semibold))
                    .minimumScaleFactor(0.7).lineLimit(horizontal ? 2 : 1)
            }
            if !parts[1].isEmpty {
                Text(parts[1]).font(.system(size: 22)).lineLimit(artwork == nil ? 6 : 3).opacity(0.84)
            }
        }
        .multilineTextAlignment(horizontal ? .center : .leading)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: horizontal ? .center : .leading)
        .foregroundStyle(selected ? .black : .white)
        .padding(.horizontal, 18).padding(.vertical, 6)
    }
}
