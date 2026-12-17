import SwiftUI

struct HelpPage: View {
    let parts: [String]
    let step: Int

    private func bullet(_ icon: String, _ ordinal: Int) -> some View {
        Group {
            switch icon {
            case "@ok": Image(systemName: "button.programmable")
            case "@back": Image(systemName: "chevron.backward.circle")
            case "@green": Image(systemName: "circle.fill").foregroundStyle(.green)
            case "@red": Image(systemName: "circle.fill").foregroundStyle(.red)
            default: Image(systemName: "\(ordinal).circle")
            }
        }.frame(width: 50)
    }

    var body: some View {
        let compact = parts.count > 15
        VStack(alignment: .leading, spacing: compact ? 14 : 26) {
            Text(parts[0]).font(.system(size: 52, weight: .bold)).lineLimit(2)
                .minimumScaleFactor(0.75).accessibilityAddTraits(.isHeader)
            if !parts[1].isEmpty {
                Text(parts[1]).font(.system(size: 27)).lineLimit(3).foregroundStyle(.secondary)
            }
            ForEach(0..<((parts.count - 3) / 3), id: \.self) { i in
                let base = i * 3 + 3
                HStack(alignment: .top, spacing: 16) {
                    bullet(parts[base], i + 1)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(parts[base + 1]).fontWeight(.semibold).lineLimit(3)
                        if !parts[base + 2].isEmpty {
                            Text(parts[base + 2]).font(.system(size: compact ? 21 : 24))
                                .lineLimit(3).foregroundStyle(.secondary)
                        }
                    }
                    if base + 3 == parts.count && !parts[2].isEmpty {
                        Spacer()
                        if parts[2] == "busy" {
                            ProgressView()
                        } else {
                            Image(systemName: parts[2] == "1" ? "checkmark.circle.fill" : "circle")
                        }
                    }
                }
                .font(.system(size: compact ? 24 : 30)).minimumScaleFactor(0.77)
                .opacity(step < 0 || step == i ? 1 : 0.62)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct DiagnosticStatus: View {
    let parts: [String]
    let state: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(parts[0]).font(.title3.bold())
            Text(parts[1]).font(.callout)
            if state == 0 {
                ProgressView()
            } else if state == 1 {
                Text(parts[2]).font(.caption).foregroundStyle(.secondary)
                Text(parts[3]).font(.system(size: 76, weight: .bold, design: .monospaced))
                    .tracking(12).environment(\.layoutDirection, .leftToRight)
            }
            if !parts[4].isEmpty {
                Text(parts[4]).font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
