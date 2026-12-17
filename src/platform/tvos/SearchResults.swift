import SwiftUI

// UISearchController owns the keyboard, scope buttons and dictation. Keep the
// grid alive across partial responses so incoming posters don't reset focus.
private struct Match: Identifiable {
    struct ID: Hashable {
        let key: [String]
        let occurrence: Int
    }
    let id: ID
    let entry: NSDictionary
    let title: String
    let image: URL?
    let channel: Bool
}

private struct Results {
    var generation = 0
    var items = [Match]()
    var status = ""
}

private final class SearchModel: ObservableObject {
    @Published var results = Results()
    var select: ((NSDictionary) -> Void)?
}

private struct SearchPoster: View {
    let match: Match
    var body: some View {
        AsyncImage(url: match.image) { phase in
            if let image = phase.image {
                image.resizable().aspectRatio(contentMode: match.channel ? .fit : .fill)
            } else {
                Image(systemName: match.channel ? "tv" : "film")
                    .font(.system(size: 48)).foregroundStyle(.secondary)
            }
        }
        .frame(width: 208, height: 302)
        .background(Color.white.opacity(0.12))
        .clipped()
    }
}

private struct ResultGrid: View {
    @ObservedObject var model: SearchModel
    private let columns = [GridItem(.adaptive(minimum: 208), spacing: 40)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 44) {
                ForEach(model.results.items) { match in
                    VStack(spacing: 22) {
                        Button {
                            model.select?(match.entry)
                        } label: {
                            SearchPoster(match: match)
                        }
                        .buttonStyle(.card)
                        .accessibilityLabel(match.title)
                        Text(match.title).font(.system(size: 24, weight: .medium))
                            .lineLimit(2).multilineTextAlignment(.center)
                            .frame(width: 218, height: 64, alignment: .top)
                            .accessibilityHidden(true)
                    }
                }
            }
            .padding(.horizontal, 45).padding(.vertical, 54)
        }
        .id(model.results.generation)
        .overlay(alignment: .top) {
            if !model.results.status.isEmpty {
                Text(model.results.status).font(.headline).foregroundStyle(.secondary)
                    .padding(.top, 54).accessibilityAddTraits(.isHeader)
            }
        }
    }
}

@MainActor @objc(MPResultGridController)
final class ResultGridController: UIViewController {
    private let model = SearchModel()
    private lazy var host = UIHostingController(rootView: ResultGrid(model: model))

    override func viewDidLoad() {
        super.viewDidLoad()
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.view.backgroundColor = .clear
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }

    @objc func display(_ rows: [NSDictionary], status: String, reset: Bool, select: @escaping (NSDictionary) -> Void) {
        model.select = select
        var counts = [[String]: Int]()
        let items = rows.map { row in
            let name = row["name"] as? String ?? ""
            let station = row["station"] as? String ?? ""
            let title = station.isEmpty ? name : "\(name) · \(station)"
            let type = row["type"] as? String ?? ""
            let source = row["poster"] as? String ?? row["logo"] as? String ?? ""
            let url = URL(string: source)
            let key = [type, (row["id"] as? String) ?? title, station]
            let id = Match.ID(key: key, occurrence: counts[key, default: 0])
            counts[key, default: 0] += 1
            return Match(
                id: id, entry: row, title: title, image: url?.scheme?.lowercased() == "https" ? url : nil,
                channel: row["sources"] != nil || type == "tv")
        }
        model.results = Results(generation: model.results.generation + (reset ? 1 : 0), items: items, status: status)
    }
}
