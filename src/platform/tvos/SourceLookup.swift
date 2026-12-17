import Foundation

struct MPSourceBatch: Sendable {
    private(set) var streams = [MPProvider: String]()
    private(set) var count = 0
    private(set) var received = 0
    private(set) var summary = ""
    private(set) var timedOut = false

    init(_ groups: [(MPProvider, [MPRelease])] = [], timedOut: Bool = false) {
        self.timedOut = timedOut
        var best = [String: (MPProvider, MPRelease)]()
        for (provider, releases) in groups {
            for release in releases {
                received += 1
                // Keep the most informative description, independent of the order the sites answered.
                if let old = best[release.hash] {
                    guard release.weight > old.1.weight ||
                            (release.weight == old.1.weight && release.channel.rawValue < old.1.channel.rawValue)
                    else { continue }
                }
                best[release.hash] = (provider, release)
            }
        }
        for provider in MPProvider.allCases {
            var rows: [MPRelease] = []
            for (owner, item) in best.values where owner == provider { rows.append(item) }
            rows.sort { a, b in
                if a.weight == b.weight { return a.hash < b.hash }
                return a.weight > b.weight
            }
            guard !rows.isEmpty,
                  let data = try? JSONSerialization.data(withJSONObject: rows.map { $0.stream }, options: [.sortedKeys]),
                  let result = String(data: data, encoding: .utf8) else { continue }
            streams[provider] = result
            count += rows.count
            let name = provider == .balandro ? "Balandro" : "Alfa"
            if !summary.isEmpty { summary += "   ·   " }
            summary += "\(name)   \(rows.count)"
        }
    }

    private enum Answer: Sendable {
        case title(MPTitle), rows(MPProvider,[MPRelease]), deadline
    }

    static func find(_ seed: MPTitle, mask: Int, using web: MPSourceReader,
                     budget: UInt64 = 7_000_000_000) async -> MPSourceBatch {
        let plan = MPChannel.plan(mask, episode: seed.video.series)
        guard !plan.isEmpty, !Task.isCancelled else { return MPSourceBatch() }
        return await withTaskGroup(of: Answer.self) { group in
            group.addTask {
                try? await Task.sleep(nanoseconds: budget)
                return .deadline
            }
            group.addTask { .title(await seed.localized(using: web)) }
            // An exact IMDb query can start while we wait for the local title.
            if let (channel, provider) = plan.first(where: { $0.0 == .yts }) {
                group.addTask { .rows(provider, await channel.releases(for: seed, owner: provider, using: web)) }
            }
            var parts: [(MPProvider,[MPRelease])] = []
            for await answer in group {
                if Task.isCancelled { group.cancelAll(); return MPSourceBatch() }
                switch answer {
                case .title(let title):
                    for (channel, provider) in plan where channel != .yts {
                        group.addTask { .rows(provider, await channel.releases(for: title, owner: provider, using: web)) }
                    }
                case .rows(let source, let items):
                    parts.append((source, items))
                    if parts.count == plan.count {
                        group.cancelAll()
                        return MPSourceBatch(parts)
                    }
                case .deadline:
                    group.cancelAll()
                    return MPSourceBatch(parts, timedOut: true)
                }
            }
            return MPSourceBatch(parts)
        }
    }
}

// This class only owns catalogue data. It cannot start a torrent or open a player.
// Lookups, manual per-provider requests and retries join the very same job.
@MainActor final class MPSourceLookup {
    static let shared = MPSourceLookup()
    struct Scope: Equatable {
        let account: UInt64
        let profile: Int32
        let mask: Int
    }
    private final class Job {
        var task: Task<Void, Never>?
        var listeners: [(MPSourceBatch) -> Void] = []
        var result: MPSourceBatch?
        var expiry: TimeInterval = 0
        var accessed: TimeInterval = 0
    }

    private var jobs: [MPVideo: Job] = [:]
    private var scope: Scope?
    private var detail: MPVideo?
    private let web: MPSourceReader
    private let now: () -> TimeInterval

    init(web: MPSourceReader = MPSourceHTTP.shared, now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.web = web
        self.now = now
    }

    private func cancel(_ video: MPVideo) {
        guard let job = jobs.removeValue(forKey: video) else { return }
        job.task?.cancel()
        let listeners = job.listeners
        job.listeners.removeAll()
        if !listeners.isEmpty {
            DispatchQueue.main.async { listeners.forEach { $0(MPSourceBatch()) } }
        }
    }

    func leave() {
        guard let old = detail else { return }
        detail = nil
        // Play replaces the screen. Allow the foreground consumer to take over.
        guard let job = jobs[old], job.result == nil, job.listeners.isEmpty else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self, weak job] in
            guard let self, let job, self.detail != old, self.jobs[old] === job,
                  job.listeners.isEmpty, job.result == nil else { return }
            self.cancel(old)
        }
    }

    var hint: String {
        guard let detail, let job = jobs[detail] else { return "" }
        guard let result = job.result else { return "Buscando enlaces…" }
        return job.expiry > now() ? result.summary : ""
    }

    func start(_ title: MPTitle, scope next: Scope, completion: ((MPSourceBatch) -> Void)? = nil) {
        if scope != next {
            for key in Array(jobs.keys) { cancel(key) }
            detail = nil
            scope = next
        }
        let video = title.video
        if completion == nil {
            if detail != video { leave() }
            detail = video
        }
        let stamp = now()
        for (key, job) in jobs where job.result != nil && stamp >= job.expiry { jobs[key] = nil }
        if let job = jobs[video] {
            job.accessed = stamp
            if let completion {
                if let result = job.result {
                    // C finishes constructing its pending list before any callback can run.
                    DispatchQueue.main.async { completion(self.scope == next ? result : MPSourceBatch()) }
                } else { job.listeners.append(completion) }
            }
            return
        }
        if jobs.count >= 8, let oldest = jobs.filter({ $0.value.listeners.isEmpty }).min(by: { $0.value.accessed < $1.value.accessed }) {
            cancel(oldest.key)
        }
        let job = Job()
        job.accessed = stamp
        if let completion { job.listeners.append(completion) }
        jobs[video] = job
        job.task = Task { [weak self, weak job, web] in
            let result = await MPSourceBatch.find(title, mask: next.mask, using: web)
            guard !Task.isCancelled, let self, let job, self.jobs[video] === job else { return }
            job.task = nil
            job.result = result
            job.expiry = self.now() + (result.count == 0 ? 15 : result.timedOut ? 30 : 240)
            let listeners = job.listeners
            job.listeners.removeAll()
            for listener in listeners { listener(result) }
        }
    }
}

typealias MPSourceAnswer = @convention(c) (UnsafePointer<CChar>, UnsafeMutableRawPointer?) -> Void

@_cdecl("mp_sources_supported")
func mpSourcesSupported(_ type: UnsafePointer<CChar>, _ vid: UnsafePointer<CChar>) -> Int32 {
    MPVideo(String(cString: type), String(cString: vid)) == nil ? 0 : 1
}

@_cdecl("mp_sources_leave") @MainActor
func mpSourcesLeave() { MPSourceLookup.shared.leave() }

@_cdecl("mp_sources_hint") @MainActor
func mpSourcesHint(_ text: UnsafeMutablePointer<CChar>, _ capacity: Int32) {
    guard capacity > 0 else { return }
    MPSourceLookup.shared.hint.withCString { value in
        if strlcpy(text, value, Int(capacity)) >= Int(capacity) { text[0] = 0 }
    }
}

@_cdecl("mp_sources_load") @MainActor
func mpSourcesLoad(_ account: UInt64, _ profile: Int32, _ mask: Int32,
                   _ type: UnsafePointer<CChar>, _ vid: UnsafePointer<CChar>,
                   _ name: UnsafePointer<CChar>, _ localized: UnsafePointer<CChar>,
                   _ year: UnsafePointer<CChar>, _ tmdb: Int32, _ source: Int32,
                   _ callback: MPSourceAnswer?, _ context: UnsafeMutableRawPointer?) {
    guard let video = MPVideo(String(cString: type), String(cString: vid)), mask != 0 else {
        if let callback { DispatchQueue.main.async { "[]".withCString { callback($0, context) } } }
        return
    }
    let scope = MPSourceLookup.Scope(account: account, profile: profile, mask: Int(mask))
    let title = MPTitle(video, name: String(cString: name), spanish: String(cString: localized),
                        year: String(cString: year).sourceYear, tmdb: Int(tmdb))
    if let callback {
        MPSourceLookup.shared.start(title, scope: scope) { batch in
            let result = MPProvider(rawValue: Int(source)).flatMap { batch.streams[$0] } ?? "[]"
            result.withCString { callback($0, context) }
        }
    } else {
        MPSourceLookup.shared.start(title, scope: scope)
    }
}
