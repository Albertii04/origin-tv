import SwiftUI

@_silgen_name("mp_tv_warp") private func tvWarp() -> Int32

// For the formats that AVKit cannot present. The time comes from the same clock as
// history and subtitle sync. Scrubbing only asks the engine to seek on confirmation.
private struct Position: Equatable {
    var elapsed = "", remaining = "", offset = ""
    var live = false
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
            if v.live {
                Label {
                    Text("EN DIRECTO").font(.headline)
                } icon: {
                    Image(systemName: "circle.fill").foregroundStyle(.red).font(.caption)
                }
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    let status = tvWarp()
                    let active = status == 1
                    Label {
                        Text("VPN").bold().strikethrough(!active)
                    } icon: {
                        Image(systemName: active ? "shield.fill" : "shield.slash")
                    }
                    .foregroundStyle(active ? Color.mint : Color.orange)
                    .accessibilityLabel(active ? "WARP activo" : "Conexión sin WARP")
                    .opacity(status < 0 ? 0 : 1)
                    .accessibilityHidden(status < 0)
                }
                Spacer()
            } else {
                stamp(v.elapsed)
                Spacer()
                if v.highlighted {
                    Label(v.offset.isEmpty ? v.elapsed : v.offset, systemImage: "arrow.left.and.right")
                        .monospacedDigit().padding(.horizontal, 22).padding(.vertical, 8)
                        .background(.regularMaterial, in: Capsule())
                }
                Spacer()
                stamp(v.remaining)
            }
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

    @objc func display(_ elapsed: String, remaining: String, offset: String,
                       live: Bool, highlighted: Bool) {
        let next = Position(elapsed: elapsed, remaining: remaining, offset: offset,
                            live: live, highlighted: highlighted)
        if next != model.value { model.value = next }
    }
}
