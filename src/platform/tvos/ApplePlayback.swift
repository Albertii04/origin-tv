import AVKit

// AVKit owns the presentation, remote and timeline. The normal player clock continues to
// drive history, P2P lifetime, episode transitions and the advanced-player handoff.
@MainActor private final class AppleSession: NSObject, @preconcurrency AVPlayerViewControllerDelegate {
    static var current: AppleSession?
    let controller = AVPlayerViewController()
    let item: AVPlayerItem
    let player: AVPlayer
    let opened = CACurrentMediaTime()
    var start: Double
    var manualSeek = false
    var outcome: Int32 = 0
    var rendered = false
    weak var owner: UIViewController?
    var preview: AVPlayerLayer?
    var presented = false

    // Keep the title artwork in place until AVFoundation has actually decoded video.
    func prepare(in presenter: UIViewController) {
        owner = presenter
        let layer = AVPlayerLayer(player: player)
        layer.frame = CGRect(x: 0, y: 0, width: 2, height: 2)
        layer.opacity = 0
        presenter.view.layer.addSublayer(layer)
        preview = layer
    }

    private func clearPreview() {
        preview?.player = nil
        preview?.removeFromSuperlayer()
        preview = nil
    }

    var initialPause = false
    var observedEnd: NSObjectProtocol?

    init(url: URL, title: String, at: Double, paused: Bool) {
        start = at
        initialPause = paused
        item = AVPlayerItem(url: url)
        player = AVPlayer(playerItem: item)
        super.init()
        let name = AVMutableMetadataItem()
        name.identifier = .commonIdentifierTitle
        name.value = title as NSString
        name.extendedLanguageTag = "und"
        item.externalMetadata = [name]
        controller.delegate = self
        controller.modalPresentationStyle = .fullScreen
        controller.showsPlaybackControls = true
        controller.transportBarCustomMenuItems = [
            UIMenu(title: "MPGC.TV", image: UIImage(systemName: "slider.horizontal.3"), children: [
                action("Fuentes", "square.3.layers.3d", 2),
                action("Subtítulos externos y sincronización", "captions.bubble", 4),
                action("Abrir en el reproductor avanzado", "play.rectangle", 1)
            ])
        ]
        observedEnd = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.outcome = 6 }
        }
    }

    private func action(_ title: String, _ symbol: String, _ code: Int32) -> UIAction {
        UIAction(title: title, image: UIImage(systemName: symbol)) { [weak self] _ in
            self?.outcome = code
        }
    }

    func playerViewControllerDidEndDismissalTransition(_ playerViewController: AVPlayerViewController) {
        if outcome == 0 { outcome = 5 }
    }

    func stop() {
        if let observedEnd { NotificationCenter.default.removeObserver(observedEnd) }
        clearPreview()
        controller.delegate = nil
        player.pause()
        controller.player = nil
        player.replaceCurrentItem(with: nil)
        if controller.presentingViewController != nil && !controller.isBeingDismissed {
            controller.dismiss(animated: false)
        }
    }

    func seek(_ seconds: Double) {
        guard !controller.requiresLinearPlayback else { return }
        if item.status != .readyToPlay { start = seconds; return }
        manualSeek = true
        player.seek(to: CMTime(seconds: max(0, seconds), preferredTimescale: 600),
                    toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in self?.manualSeek = false }
        }
    }

    func poll(_ values: UnsafeMutablePointer<Double>) -> Int32 {
        if outcome != 0 { return outcome }
        if item.status == .failed || player.status == .failed { return 1 }
        if !rendered && CACurrentMediaTime() - opened > 15 { return 1 }
        guard item.status == .readyToPlay else { return 0 }
        if start > 0 {
            let from = start
            start = 0
            seek(from)
        }
        if !presented {
            guard !manualSeek, preview?.isReadyForDisplay == true else { return 0 }
            guard let owner, owner.presentedViewController == nil else { return 1 }
            clearPreview()
            controller.player = player
            presented = true
            owner.present(controller, animated: false)
            if !initialPause { player.play() }
        }
        let seconds = player.currentTime().seconds
        let duration = item.duration.seconds
        rendered = rendered || controller.isReadyForDisplay
        values[0] = seconds.isFinite ? seconds : 0
        values[1] = duration.isFinite ? duration : 0
        values[2] = Double(item.presentationSize.width)
        values[3] = Double(item.presentationSize.height)
        values[4] = rendered ? 1 : 0
        values[5] = player.timeControlStatus == .paused ? 1 : 0
        values[6] = player.timeControlStatus == .waitingToPlayAtSpecifiedRate ? 1 : 0
        values[7] = manualSeek ? 1 : 0
        values[8] = item.loadedTimeRanges.last?.timeRangeValue.end.seconds ?? 0
        return 0
    }
}

@_cdecl("mp_av_open") @MainActor
func avOpen(_ parent: UnsafeRawPointer?, _ link: UnsafePointer<CChar>, _ name: UnsafePointer<CChar>,
            _ start: Double, _ paused: Int32, _ audio: UnsafePointer<CChar>, _ live: Int32) -> Int32 {
    guard let parent, AppleSession.current == nil else { return 0 }
    let presenter = Unmanaged<UIViewController>.fromOpaque(parent).takeUnretainedValue()
    let path = String(cString: link)
    guard presenter.viewIfLoaded?.window != nil, presenter.presentedViewController == nil,
          let url = path.hasPrefix("/") ? URL(fileURLWithPath: path) : URL(string: path),
          ["https", "http", "file"].contains(url.scheme?.lowercased() ?? ""),
          ["mp4", "mov", "m4v", "m3u8"].contains(url.pathExtension.lowercased()) else { return 0 }
    let session = AppleSession(url: url, title: (live != 0 ? "EN DIRECTO · " : "") + String(cString: name), at: start, paused: paused != 0)
    session.controller.requiresLinearPlayback = live != 0
    if live == 0 { session.item.preferredForwardBufferDuration = 300 }
    let language = String(cString: audio)
    if !language.isEmpty {
        let tags = language == "spa" ? ["es-ES", "es", "spa"] : language == "eng" ? ["en", "eng"] : [language]
        session.player.setMediaSelectionCriteria(AVPlayerMediaSelectionCriteria(
            preferredLanguages: tags, preferredMediaCharacteristics: nil), forMediaCharacteristic: .audible)
    }
    AppleSession.current = session
    session.prepare(in: presenter)
    return 1
}

@_cdecl("mp_av_poll") @MainActor
func avPoll(_ values: UnsafeMutablePointer<Double>) -> Int32 {
    AppleSession.current?.poll(values) ?? 1
}

@_cdecl("mp_av_command") @MainActor
func avCommand(_ command: Int32, _ number: Double) {
    guard let session = AppleSession.current else { return }
    switch command {
    case 0:
        AppleSession.current = nil
        session.stop()
    case 1: session.player.pause()
    case 2: session.player.play()
    case 3: session.seek(number)
    case 4: session.player.volume = Float(number)
    case 5: session.player.defaultRate = Float(number)
    default: break
    }
}
