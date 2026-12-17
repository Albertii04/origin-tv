import TVServices

final class ContentProvider: TVTopShelfContentProvider {
    override func loadTopShelfContent() async -> (any TVTopShelfContent)? {
        guard let snapshot = ShelfSnapshot.read(), !snapshot.items.isEmpty,
              let scheme = Bundle.main.object(forInfoDictionaryKey: "MPGCShelfScheme") as? String else { return nil }
        let items = snapshot.items.compactMap { entry -> TVTopShelfSectionedItem? in
            guard let detail = URL(string: "\(scheme)://detail/\(entry.token)"),
                  let play = URL(string: "\(scheme)://play/\(entry.token)") else { return nil }
            let item = TVTopShelfSectionedItem(identifier: entry.token)
            item.title = entry.title
            item.imageShape = .hdtv
            item.setImageURL(entry.artwork, for: .screenScale1x)
            item.setImageURL(entry.artwork, for: .screenScale2x)
            item.playbackProgress = Double(entry.progress) / 100
            item.displayAction = TVTopShelfAction(url: detail)
            item.playAction = TVTopShelfAction(url: play)
            return item
        }
        guard !items.isEmpty else { return nil }
        let section = TVTopShelfItemCollection(items: items)
        section.title = snapshot.watching ? "Seguir viendo" : "Destacados"
        return TVTopShelfSectionedContent(sections: [section])
    }
}
