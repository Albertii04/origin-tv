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
    @FocusState private var cursor: Int?
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    private let symbols = ["g_heart": "heart", "g_bolt": "bolt", "set_play": "play.circle",
        "set_subs": "captions.bubble", "set_aud": "speaker.wave.2", "g_spark": "sparkles",
        "set_look": "paintpalette", "set_tabs": "rectangle.split.3x1", "set_lang": "globe",
        "set_acct": "person.crop.circle", "set_addon": "puzzlepiece.extension", "set_keys": "key",
        "info": "info.circle", "set_out": "rectangle.portrait.and.arrow.right"]

    private func cell(_ row: Preference) -> some View {
        let sidebar = row.id < 1000
        return Button {
            if model.page.active == row.id { model.press?(4) }
        } label: {
            HStack(spacing: 21) {
                if sidebar {
                    Image(systemName: symbols[row.icon] ?? "gearshape").frame(width: 40)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(row.name).font(.system(size: 30, weight: .medium)).lineLimit(2)
                    if !sidebar && !row.detail.isEmpty {
                        Text(row.detail).font(.system(size: 23)).opacity(0.73).lineLimit(3)
                    }
                }
                Spacer(minLength: 4)
                switch row.style {
                case 1, 2:
                    Color.clear.frame(width: 70, height: 40).overlay {
                            Capsule().fill(row.style == 2 ? Color.green : .gray.opacity(0.6))
                                .frame(width: 66, height: 38)
                                .overlay(alignment: row.style == 2 ? .trailing : .leading) {
                                    Circle().fill(.white).padding(4)
                                }
                        }.frame(width: 70).accessibilityLabel(row.value)
                case 3: Image(systemName: "checkmark")
                case 4: Image(systemName: "arrow.up.arrow.down")
                default:
                    if !row.value.isEmpty {
                        Text(row.value).font(.system(size: 26)).lineLimit(2).opacity(0.8)
                    }
                    if row.style == 5 { Image(systemName: "chevron.right").font(.caption) }
                }
            }
            .padding(.horizontal, 22).padding(.vertical, 15)
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
            .foregroundStyle(cursor == row.id ? Color.black : Color.white)
            .background(RoundedRectangle(cornerRadius: 19, style: .continuous)
                .fill(cursor == row.id ? Color.clear : .white.opacity(row.style == 6 ? 0.21 : sidebar ? 0.001 : 0.075)))
            .opacity(row.style == -1 ? 0.5 : 1)
        }
        .buttonStyle(.plain)
        .focused($cursor, equals: row.id)
        .id(row.id)
    }

    private func column(_ rows: [Preference], sidebar: Bool) -> some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 11) {
                    if !sidebar {
                        if let preview = model.page.preview {
                            PreviewSlot(content: preview).frame(height: model.page.previewHeight)
                        }
                        if !model.page.hint.isEmpty {
                            Text(model.page.hint).font(.caption).foregroundStyle(.secondary).padding(.bottom)
                        }
                    }
                    ForEach(rows) { row in
                        if sidebar && !row.detail.isEmpty {
                            Text(row.detail).font(.system(size: 24, weight: .semibold))
                                .foregroundStyle(.secondary).padding(.leading, 22).padding(.top, 14)
                        }
                        cell(row)
                    }
                }.padding(.horizontal, 22).padding(.vertical, 16)
            }
            .scrollIndicators(.hidden)
            .onChange(of: model.page.active, initial: true) { _, target in
                guard rows.contains(where: { $0.id == target }) else { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { reader.scrollTo(target) }
                cursor = target
            }
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 62) {
            column(model.page.categories, sidebar: true).frame(width: 548)
            VStack(alignment: .leading, spacing: 12) {
                Text(model.page.title).font(.system(size: 48, weight: .bold)).lineLimit(1)
                    .minimumScaleFactor(0.65).padding(.leading, 25)
                column(model.page.rows, sidebar: false)
            }.padding(.top, 18)
        }
        .padding(.horizontal, 110).padding(.bottom, 40)
        .environment(\.colorScheme, .dark)
        .ignoresSafeArea()
        .onMoveCommand { direction in
            switch direction {
            case .up: model.press?(0)
            case .down: model.press?(1)
            case .left: model.press?(2)
            case .right: model.press?(3)
            default: break
            }
        }
        .onExitCommand { model.press?(5) }
        .onChange(of: cursor) { _, new in
            if new != model.page.active { cursor = model.page.active }
        }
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

    @objc func display(_ title: String, active: Int, categories: NSArray, rows: NSArray, hint: String,
                       preview: UIView?, height: CGFloat, press: @escaping (Int32) -> Void) {
        model.press = press
        model.page = PreferencePage(title: title, active: active,
            categories: categories.compactMap { ($0 as? NSArray).map(Preference.init) },
            rows: rows.compactMap { ($0 as? NSArray).map(Preference.init) },
            hint: hint, preview: preview, previewHeight: height)
    }
}
