import SwiftUI

struct Ratings: View {
    let parts: [String]
    let total: Double
    var body: some View {
        HStack(spacing: 24) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(parts[0]).font(.system(size: 70, weight: .heavy))
                    Text("/10").font(.system(size: 24, weight: .bold)).foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    Text(parts[1]).bold()
                    Text(parts[2]).foregroundStyle(.secondary)
                }.font(.system(size: 20)).lineLimit(1).minimumScaleFactor(0.66)
            }.frame(width: 216, alignment: .leading)
            if total > 0 {
                VStack(spacing: 0) {
                    ForEach(0..<10, id: \.self) { i in
                        let fraction = (Double(parts[i + 3]) ?? 0) / total
                        HStack(spacing: 10) {
                            Text("\(10-i)").frame(width: 25, alignment: .trailing)
                            GeometryReader { bar in
                                Capsule().fill(.white.opacity(0.1))
                                    .overlay(alignment: .leading) {
                                        Capsule().fill(.blue).frame(width: bar.size.width * fraction)
                                    }
                            }.frame(height: 8)
                            Text(fraction.formatted(.percent.precision(.fractionLength(0))))
                                .frame(width: 54, alignment: .leading)
                        }.frame(height: 14)
                    }
                }.font(.system(size: 15, weight: .medium).monospacedDigit())
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

struct Review: View {
    let parts: [String]
    let focused: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Text(parts[0].prefix(1).uppercased()).font(.system(size: 20, weight: .bold))
                    .frame(width: 40, height: 40).background(.blue.opacity(0.35), in: Circle())
                Text(parts[0]).font(.system(size: 24, weight: .bold))
                Text(parts[1]).opacity(0.7)
                Spacer()
                Text(parts[2]).bold()
            }.lineLimit(1)
            Text(parts[3]).font(.system(size: 23)).lineSpacing(3).lineLimit(Int(parts[6]) ?? 1)
            Spacer(minLength: 0)
            HStack {
                Text(parts[4]).bold()
                Text(parts[5])
            }.lineLimit(1).opacity(0.76).padding(.trailing, 160)
        }
        .font(.system(size: 20))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(16)
        .foregroundStyle(focused ? Color.black : Color.white)
        .background(focused ? .white : .white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18))
    }
}
