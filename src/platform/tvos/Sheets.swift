import SwiftUI

private struct Sheet: View {
    let title: String
    let subtitle: String
    let choices: [String]
    let menu: Bool
    let initial: Int
    let choose: (Int32) -> Void
    @FocusState private var cursor: Int?

    private var heading: some View {
        Text(title).font(.title3.bold()).multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)
    }

    private var actions: some View {
        ForEach(choices.indices, id: \.self) { i in
            Button {
                choose(Int32(i))
            } label: {
                Text(choices[i]).frame(maxWidth: .infinity, alignment: menu ? .leading : .center)
            }.focused($cursor, equals: i)
        }
    }

    var body: some View {
        ZStack(alignment: menu ? .trailing : .center) {
            Color.black.opacity(0.52).ignoresSafeArea()
            VStack(spacing: 24) {
                heading
                if menu {
                    if !subtitle.isEmpty {
                        Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                    }
                    List { actions }
                        .frame(maxHeight: min(700, CGFloat(choices.count) * 84 + 42))
                } else {
                    if !subtitle.isEmpty {
                        if subtitle.count < 250 && !subtitle.contains("\n") {
                            Text(subtitle).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        } else {
                            ViewThatFits(in: .vertical) {
                                Text(subtitle).multilineTextAlignment(.center).fixedSize(
                                    horizontal: false, vertical: true)
                                ScrollView { Text(subtitle).frame(maxWidth: .infinity, alignment: .leading) }
                                    .focusable()
                            }.frame(maxHeight: 540)
                        }
                    }
                    HStack(spacing: 32) { actions }.padding(.top, 16)
                }
            }
            .padding(menu ? 40 : 64)
            .frame(width: menu ? 800 : 1100)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 44, style: .continuous))
            .padding(66)
        }
        .environment(\.colorScheme, .dark)
        .onAppear { cursor = initial }
        .onExitCommand { choose(-1) }
    }
}

@MainActor @objc(MPSheetController)
final class SheetController: UIViewController {
    private var host: UIHostingController<Sheet>?

    @objc func display(
        _ title: String, subtitle: String, choices: [String], menu: Bool, initial: Int,
        choose: @escaping (Int32) -> Void
    ) {
        let sheet = Sheet(
            title: title, subtitle: subtitle, choices: choices, menu: menu,
            initial: initial, choose: choose)
        let controller = UIHostingController(rootView: sheet)
        controller.safeAreaRegions = []
        addChild(controller)
        controller.view.frame = view.bounds
        controller.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        controller.view.backgroundColor = .clear
        view.addSubview(controller.view)
        controller.didMove(toParent: self)
        host = controller
        view.accessibilityViewIsModal = true
    }
}
