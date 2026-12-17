import SwiftUI

// Origin owns the preference values and side effects. These snapshots never retain C pointers.
private struct Preference: Identifiable {
    let id: Int
    let name, detail, value, icon: String
    let style: Int
    init(_ row: NSArray) {
        id = row[0] as! Int
        name = row[1] as! String
        detail = row[2] as! String
        value = row[3] as! String
        icon = row[4] as! String
        style = row[5] as! Int
    }
}

private struct PreferencePage {
    var title = ""
    var language = Locale.current.identifier
    var active = 0
    var categories = [Preference]()
    var rows = [Preference]()
    var hint = ""
    var preview: UIView?
    var previewHeight = CGFloat.zero
}

private class PreferenceModel: ObservableObject {
    @Published var page = PreferencePage()
    var press: ((Int32) -> Void)?
}

private struct PreviewSlot: UIViewRepresentable {
    let content: UIView
    func makeUIView(context: Context) -> UIView { content }
    func updateUIView(_ uiView: UIView, context: Context) {}
}

private struct Preferences: View {
    @ObservedObject var model: PreferenceModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var cursor: Int?

    private let symbols = [
        "g_heart": "heart", "g_bolt": "bolt", "set_play": "play.circle",
        "set_subs": "captions.bubble", "set_aud": "speaker.wave.2", "g_spark": "sparkles",
        "set_look": "paintpalette", "set_tabs": "rectangle.split.3x1", "set_lang": "globe",
        "set_acct": "person.crop.circle", "set_addon": "puzzlepiece.extension", "set_keys": "key",
        "info": "info.circle", "set_out": "rectangle.portrait.and.arrow.right",
    ]

    private var page: PreferencePage { model.page }
    private var depth: Int { page.active / 1000 }
    private var rows: [Preference] { depth == 0 ? page.categories : page.rows }
    private var selected: Preference? { rows.first { $0.id == (cursor ?? page.active) } }
    private var category: Preference? { page.categories.first { $0.style == 6 } }
    private var groups: [[Preference]] {
        var sections = [[Preference]]()
        for row in rows {
            if sections.isEmpty || (depth == 0 && !row.detail.isEmpty) { sections.append([]) }
            sections[sections.count - 1].append(row)
        }
        return sections
    }

    private func activate(_ row: Preference) {
        model.press?(Int32(20000 + row.id))
    }

    @ViewBuilder private func cell(_ row: Preference) -> some View {
        if row.style == 1 || row.style == 2 {
            let control = Toggle(row.name, isOn: Binding(get: { row.style == 2 }, set: { _ in activate(row) }))
                .accessibilityHint(row.detail)
            if #available(tvOS 18, *) {
                control.toggleStyle(.switch)
            } else {
                control
            }
        } else {
            Button {
                activate(row)
            } label: {
                HStack(spacing: 20) {
                    if row.id < 1000 {
                        Image(systemName: symbols[row.icon] ?? "gearshape")
                            .frame(width: 48).accessibilityHidden(true)
                    }
                    Text(row.name).multilineTextAlignment(.leading)
                    Spacer(minLength: 10)
                    if !row.value.isEmpty {
                        Text(row.value).foregroundStyle(.secondary)
                            .multilineTextAlignment(.trailing)
                    }
                    if row.style == 3 || row.style == 4 {
                        Image(systemName: row.style == 3 ? "checkmark" : "arrow.up.arrow.down")
                            .accessibilityHidden(true)
                    } else if row.style == 5 || row.id < 1000 && row.icon != "set_out" {
                        Image(systemName: "chevron.forward").font(.caption).accessibilityHidden(true)
                    }
                }
            }
            .disabled(row.style == -1)
            .accessibilityLabel(row.name)
            .accessibilityValue(row.value)
            .accessibilityHint(depth == 0 ? "" : row.detail)
            .accessibilityAddTraits(row.style == 3 || row.style == 4 ? .isSelected : [])
        }
    }

    private var context: some View {
        VStack(spacing: 32) {
            if depth != 0, let preview = page.preview {
                PreviewSlot(content: preview)
                    .frame(width: 980, height: page.previewHeight)
                    .scaleEffect(0.65)
                    .frame(width: 637, height: page.previewHeight * 0.65)
            } else {
                Image(systemName: symbols[(depth == 0 ? selected : category)?.icon ?? ""] ?? "gearshape")
                    .font(.system(size: 110, weight: .light)).accessibilityHidden(true)
            }
            Text(page.title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            if depth != 0 {
                Text(page.hint.isEmpty ? selected?.detail ?? "" : page.hint)
                    .font(.callout).foregroundStyle(.secondary)
                    .accessibilityHidden(page.hint.isEmpty)
            }
        }
        .multilineTextAlignment(.center)
        .frame(width: 650)
    }

    private var options: some View {
        List {
            ForEach(groups, id: \.first?.id) { group in
                Section {
                    ForEach(group) { row in
                        cell(row).focused($cursor, equals: row.id).id(row.id)
                    }
                } header: {
                    if depth == 0, let heading = group.first?.detail, !heading.isEmpty { Text(heading) }
                }
            }
        }
        .id(depth)
        .transition(reduceMotion ? .opacity : .offset(x: depth == 0 ? -32 : 32).combined(with: .opacity))
        .onChange(of: cursor) { _, value in
            guard let value, rows.contains(where: { $0.id == value }), page.active != value else { return }
            model.press?(Int32(10000 + value))
        }
    }

    var body: some View {
        HStack(spacing: 70) {
            context
            ScrollViewReader { reader in
                Group {
                    if rows.contains(where: { $0.style == 4 }) {
                        options.onMoveCommand { direction in
                            if direction == .up { model.press?(0) }
                            if direction == .down { model.press?(1) }
                        }
                    } else {
                        options
                    }
                }
                .onChange(of: page.active, initial: true) { _, target in
                    guard target != cursor else { return }
                    reader.scrollTo(target)
                    cursor = target
                }
            }
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.26), value: depth)
        .padding(.horizontal, 110).padding(.vertical, 60)
        .background(Color(white: 0.075).ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .environment(\.locale, Locale(identifier: page.language))
        .onExitCommand { model.press?(5) }
    }
}

@MainActor @objc(MPPreferencesController)
final class PreferencesController: UIViewController {
    private let model = PreferenceModel()
    private lazy var host = UIHostingController(rootView: Preferences(model: model))
    override func viewDidLoad() {
        super.viewDidLoad()
        addChild(host)
        host.safeAreaRegions = []
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.view.backgroundColor = .clear
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }

    @objc func display(
        _ title: String, language: String, active: Int, categories: NSArray, rows: NSArray, hint: String,
        preview: UIView?, height: CGFloat, press: @escaping (Int32) -> Void
    ) {
        model.press = press
        model.page = PreferencePage(
            title: title, language: language, active: active,
            categories: categories.compactMap { ($0 as? NSArray).map(Preference.init) },
            rows: rows.compactMap { ($0 as? NSArray).map(Preference.init) },
            hint: hint, preview: preview, previewHeight: height)
    }
}
