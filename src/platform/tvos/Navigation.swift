import SwiftUI

// A page keeps its UIKit focus targets, parallax and video cutouts. SwiftUI owns
// insertion and removal. Only the current page can receive remote input.
private struct PageContent: UIViewRepresentable {
    let page: UIView
    func makeUIView(context: Context) -> UIView { page }
    func updateUIView(_ uiView: UIView, context: Context) {}
}

private struct Destination: Identifiable, Equatable {
    let id: Int
    let label, symbol: String
    let x, width: CGFloat
    let current, profile: Bool

    init(_ values: [Any]) {
        id = values[0] as! Int
        label = values[1] as! String
        symbol = values[2] as! String
        x = (values[3] as! NSNumber).doubleValue
        width = (values[4] as! NSNumber).doubleValue
        current = values[5] as! Bool
        profile = values[6] as! Bool
    }
}

private struct MenuState: Equatable {
    var items = [Destination]()
    var logo: UIImage?
    var name = ""
    var tint = 0
    var guest = false
    var selection = -1
    var provider = false
    var enabled = false
}

// One movement per physical press. Touchpad momentum arrives as a burst
// of MoveCommands without press events, so wait for quiet before rearming.
struct MenuStepGate {
    private var held = 0
    private var consumed = false
    private var lastDirection = 0
    private var lastTime = -Double.infinity

    mutating func begin(_ direction: Int) {
        guard held != direction else { return }
        held = direction
        consumed = false
    }

    mutating func end() { held = 0 }

    mutating func accept(_ direction: Int, now: Double) -> Bool {
        if held != 0 {
            guard direction == held && !consumed else { return false }
            consumed = true
        } else if lastDirection == direction && now - lastTime < 0.34 {
            lastTime = now
            return false
        }
        lastTime = now
        lastDirection = direction
        return true
    }
}

// Observe the Siri Remote without consuming Select, Menu or system gestures.
private final class MenuPressObserver: UIGestureRecognizer {
    var began: ((Int) -> Void)?
    var ended: (() -> Void)?
    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent) {
        for p in presses where p.type == .leftArrow || p.type == .rightArrow {
            began?(p.type == .leftArrow ? -1 : 1)
        }
    }
    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent) { state = .failed }
    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent) { state = .failed }
    override func reset() { ended?(); super.reset() }
    override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }
}

private final class NavigationModel: ObservableObject {
    var gate = MenuStepGate()
    @Published var page: UIView?
    @Published var menu = MenuState()
    var movement: Int = 0
    var anchor = UnitPoint.center
    var command: ((Int32, Int32) -> Void)?
}

private struct TabStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.72 : 1)
    }
}

private struct NavigationBar: View {
    @ObservedObject var model: NavigationModel
    @FocusState private var cursor: Int?
    @Namespace private var scope
    @Environment(\.resetFocus) private var resetFocus
    @Namespace private var highlight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var menu: MenuState { model.menu }

    @ViewBuilder private var avatar: some View {
        if let logo = menu.logo {
            Image(uiImage: logo).resizable().scaledToFill()
        } else if let initial = menu.name.first {
            let tint = menu.tint
            Color(
                red: Double(tint >> 16 & 255) / 255, green: Double(tint >> 8 & 255) / 255,
                blue: Double(tint & 255) / 255
            )
            .overlay { Text(String(initial).uppercased()).font(.system(size: 28, weight: .bold)) }
        } else {
            Image(systemName: "person.crop.circle.fill").resizable().scaledToFit()
        }
    }

    private func tab(_ item: Destination) -> some View {
        let focused = cursor == item.id && menu.enabled
        return Button {
            model.command?(1, Int32(item.id))
        } label: {
            ZStack {
                if item.profile {
                    avatar.frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: 8))
                        .overlay(alignment: .leading) {
                            if menu.guest {
                                Text("Vincular Stremio").font(.system(size: 23, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.85)).fixedSize().offset(x: 72)
                            }
                        }
                    if focused {
                        RoundedRectangle(cornerRadius: 14).strokeBorder(.white, lineWidth: 3)
                    }
                } else {
                    if focused {
                        Capsule().fill(.white).matchedGeometryEffect(id: "selection", in: highlight)
                    } else if item.current && !menu.enabled {
                        Capsule().fill(.white.opacity(0.18))
                    }
                    HStack(spacing: 10) {
                        if !item.symbol.isEmpty { Image(systemName: item.symbol) }
                        if item.symbol.isEmpty || menu.provider {
                            Text(item.label).lineLimit(1).minimumScaleFactor(0.70)
                        }
                    }
                    .foregroundStyle(focused ? Color.black : Color.white)
                    .font(.system(size: 28, weight: .medium))
                    .padding(.horizontal, 12)
                }
            }
            .frame(width: item.width, height: 60)
            .contentShape(Capsule())
        }
        .buttonStyle(TabStyle())
        .disabled(cursor == nil && item.id != menu.selection)
        .focused($cursor, equals: item.id)
        .prefersDefaultFocus(menu.enabled && menu.selection == item.id, in: scope)
        .accessibilityLabel(item.profile && menu.guest ? "Vincular Stremio" : item.label)
        .accessibilityAddTraits(item.current ? .isSelected : [])
        .position(x: item.x + item.width / 2, y: 56)
    }

    var body: some View {
        ZStack {
            if menu.provider, let logo = menu.logo {
                let tile = abs(logo.size.width / logo.size.height - 5 / 3) < 0.001
                Image(uiImage: logo).resizable().scaledToFit()
                    .frame(width: tile ? 150 : 208, height: tile ? 90 : 74, alignment: .leading)
                    .position(x: tile ? 133 : 162, y: 56).accessibilityHidden(true)
            }
            ForEach(menu.items) { item in tab(item) }
        }
        .frame(width: 1920, height: 112)
        .focusScope(scope)
        .environment(\.layoutDirection, .leftToRight)
        .animation(reduceMotion ? nil : .smooth(duration: 0.22), value: cursor)
        .allowsHitTesting(menu.enabled)
        .disabled(!menu.enabled)
        .onChange(of: menu, initial: true) { old, state in
            if !state.enabled { model.gate = MenuStepGate() }
            let target = state.enabled ? state.selection : nil
            if state.enabled && (!old.enabled || cursor == nil) { resetFocus(in: scope) }
            if cursor != target && (cursor != nil || target == nil) { cursor = target }
        }
        .onChange(of: cursor) { old, next in
            guard menu.enabled, let next, next != menu.selection else { return }
            if old == nil {
                cursor = menu.selection
                return
            }
            model.command?(0, Int32(next))
        }
        .onMoveCommand { direction in
            guard menu.enabled else { return }
            switch direction {
            case .down: model.command?(2, 0)
            case .left, .right:
                let delta = direction == .left ? -1 : 1
                guard model.gate.accept(delta, now: ProcessInfo.processInfo.systemUptime) else { return }
                let items = menu.items.sorted { $0.x < $1.x }
                guard let i = items.firstIndex(where: { $0.id == (cursor ?? menu.selection) }) else { return }
                let j = i + delta
                if items.indices.contains(j) { cursor = items[j].id }
            default: break
            }
        }
        .onPlayPauseCommand { model.command?(4, 0) }
        .onExitCommand { model.command?(3, 0) }
    }
}

private struct SceneStack: View {
    @ObservedObject var model: NavigationModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var change: AnyTransition {
        guard !reduceMotion else { return .opacity }
        switch model.movement {
        case 1:
            return .asymmetric(
                insertion: .scale(scale: 0.94, anchor: model.anchor).combined(with: .opacity),
                removal: .opacity)
        case 2:
            return .asymmetric(
                insertion: .opacity,
                removal: .scale(scale: 0.94, anchor: model.anchor).combined(with: .opacity))
        case 3, 4:
            let distance: CGFloat = model.movement == 3 ? 52 : -52
            return .asymmetric(
                insertion: .offset(x: distance).combined(with: .opacity),
                removal: .offset(x: -distance).combined(with: .opacity))
        default: return .opacity
        }
    }

    var body: some View {
        ZStack(alignment: .top) {
            if let page = model.page {
                PageContent(page: page)
                    .id(ObjectIdentifier(page))
                    .transition(change)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if !model.menu.items.isEmpty {
                NavigationBar(model: model).id(model.menu.provider).zIndex(1)
            }
        }
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
    }
}

@MainActor @objc(MPNavigationController)
final class NavigationController: UIViewController {
    private let model = NavigationModel()
    private lazy var host = UIHostingController(rootView: SceneStack(model: model))

    override func viewDidLoad() {
        super.viewDidLoad()
        addChild(host)
        host.safeAreaRegions = []
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.view.backgroundColor = .clear
        view.addSubview(host.view)
        host.didMove(toParent: self)
        let observer = MenuPressObserver(target: nil, action: nil)
        observer.allowedPressTypes = [UIPress.PressType.leftArrow, .rightArrow].map { NSNumber(value: $0.rawValue) }
        observer.allowedTouchTypes = []
        observer.cancelsTouchesInView = false
        observer.delaysTouchesBegan = false
        observer.delaysTouchesEnded = false
        observer.began = { [weak self] direction in
            guard let self, self.model.menu.enabled else { return }
            self.model.gate.begin(direction)
        }
        observer.ended = { [weak self] in self?.model.gate.end() }
        host.view.addGestureRecognizer(observer)
    }

    @objc func show(_ page: UIView, movement: Int, origin: CGPoint) {
        model.page?.isUserInteractionEnabled = false
        model.page?.accessibilityElementsHidden = true
        model.movement = movement
        model.anchor = UnitPoint(x: min(1, max(0, origin.x / 1920)), y: min(1, max(0, origin.y / 1080)))
        let immediate = model.page == nil || movement < 0
        let reduced = UIAccessibility.isReduceMotionEnabled
        let duration = reduced ? 0.15 : movement >= 3 ? 0.29 : 0.36
        withAnimation(immediate ? nil : .smooth(duration: duration)) {
            model.page = page
        }
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
    }

    @objc func update(
        _ items: [[Any]], identity: [Any], selection: Int, provider: Bool, enabled: Bool,
        command: @escaping (Int32, Int32) -> Void
    ) {
        var state = MenuState(
            items: items.map(Destination.init), selection: selection, provider: provider,
            enabled: enabled)
        if identity.count == 4 {
            state.logo = identity[0] as? UIImage
            state.name = identity[1] as? String ?? ""
            state.tint = identity[2] as? Int ?? 0
            state.guest = identity[3] as? Bool ?? false
        }
        model.command = command
        if state != model.menu { model.menu = state }
    }
}
