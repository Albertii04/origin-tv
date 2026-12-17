import SwiftUI

// For the formats that AVKit cannot present. The time comes from the same clock as
// history and subtitle sync. Scrubbing only asks the engine to seek on confirmation.
private struct Position: Equatable {
    var elapsed = "", remaining = "", offset = ""
    var fraction = 0.0, buffered = 0.0
    var segments = [Double]()
    var highlighted = false
}

private final class ClockModel: ObservableObject {
    @Published var value = Position()
}

private struct Timeline: View {
    @ObservedObject var model: ClockModel
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    var body: some View {
        let v = model.value
        HStack(spacing: 21) {
            stamp(v.elapsed)
            GeometryReader { geo in
                let width = geo.size.width
                let x = width * v.fraction
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.23))
                    Capsule().fill(.white.opacity(0.33)).frame(width: width * v.buffered)
                    Capsule().fill(.white).frame(width: x)
                    ForEach(0 ..< v.segments.count / 2, id: \.self) { i in
                        let start = v.segments[i * 2]
                        let end = v.segments[i * 2 + 1]
                        Capsule().fill(.orange.opacity(0.85))
                            .frame(width: max(4, width * (end - start))).offset(x: width * start)
                    }
                }
                .frame(height: v.highlighted ? 14 : 8)
                .frame(height: geo.size.height)
                .overlay(alignment: .leading) {
                    if v.highlighted {
                        Circle().fill(.white).frame(width: 31, height: 31).shadow(radius: 5)
                            .offset(x: x - 15.5)
                    }
                }
                .overlay(alignment: .leading) {
                    if !v.offset.isEmpty {
                        Text(v.offset).font(.system(size: 26, weight: .semibold)).monospacedDigit()
                            .padding(.horizontal, 21).padding(.vertical, 9)
                            .background(.regularMaterial, in: Capsule())
                            .offset(x: min(width - 150, max(0, x - 75)), y: -56)
                    }
                }
            }
            stamp(v.remaining)
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: v.highlighted)
        .ignoresSafeArea()
    }

    private func stamp(_ value: String) -> some View {
        Text(value).font(.system(size: 28, weight: .semibold)).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.7).frame(width: 133)
    }
}

@MainActor @objc(MPTimelineController)
final class TimelineController: UIViewController {
    private let model = ClockModel()
    private lazy var host = UIHostingController(rootView: Timeline(model: model))
    override func viewDidLoad() {
        super.viewDidLoad()
        addChild(host)
        host.safeAreaRegions = []
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.view.backgroundColor = .clear
        view.addSubview(host.view)
        host.didMove(toParent: self)
        view.isUserInteractionEnabled = false
    }

    @objc func display(_ elapsed: String, remaining: String, offset: String, fraction: Double,
                       buffered: Double, segments: [Double], highlighted: Bool) {
        let next = Position(elapsed: elapsed, remaining: remaining, offset: offset,
                            fraction: fraction, buffered: buffered, segments: segments, highlighted: highlighted)
        if next != model.value { model.value = next }
    }
}
