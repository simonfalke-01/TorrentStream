#if os(macOS)
import SwiftUI
import AppKit
import AVKit
import ObjectiveC
import VLCKit

/// Where libVLC draws on the Mac, and the hand-off point for Picture in Picture.
///
/// libVLC adds its own video view inside `view`, which sits in the player window's video area. libVLC needs a
/// non-zero size when its output starts, so `view` begins at a typical window size.
final class VideoOutput: NSObject, VLCDrawable, VLCPictureInPictureDrawable {
    let view: NSView
    private let controls: PiPMediaControls
    private(set) weak var pip: (any VLCPictureInPictureWindowControlling)?
    /// Called on the main thread when PiP becomes available, and when it starts or stops.
    var onPiPReady: (() -> Void)?
    var onPiPChange: ((Bool) -> Void)?
    var onPiPRestore: (() -> Void)?
    /// What PiP's own play and pause buttons do.
    var onPlay: (() -> Void)? {
        get { controls.onPlay }
        set { controls.onPlay = newValue }
    }
    var onPause: (() -> Void)? {
        get { controls.onPause }
        set { controls.onPause = newValue }
    }

    private(set) var isPiPEngaged = false
    private weak var inlineHost: NSView?

    init(player: VLCMediaPlayer) {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 1280, height: 720))
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.black.cgColor
        view.autoresizingMask = [.width, .height]
        view.autoresizesSubviews = true
        controls = PiPMediaControls(player: player)
        super.init()
    }

    func shutdown() {}

    // MARK: VLCDrawable

    func addSubview(_ subview: NSView!) {
        guard let subview else { return }
        view.addSubview(subview)
        subview.frame = view.bounds
        subview.autoresizingMask = [.width, .height]
    }

    func bounds() -> CGRect { view.bounds }

    // MARK: VLCPictureInPictureDrawable

    func mediaController() -> (any VLCPictureInPictureMediaControlling)! { controls }

    func pictureInPictureReady() -> (((any VLCPictureInPictureWindowControlling)?) -> Void)! {
        { [weak self] controller in
            DispatchQueue.main.async {
                guard let self, let controller else { return }
                self.adopt(controller)
            }
        }
    }

    func startPictureInPicture() { pip?.startPictureInPicture() }

    func stopPictureInPicture() { pip?.stopPictureInPicture() }
    func invalidatePlaybackState() { pip?.invalidatePlaybackState() }

    private func adopt(_ controller: any VLCPictureInPictureWindowControlling) {
        pip = controller
        controller.stateChangeEventHandler = { [weak self] started in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isPiPEngaged = started
                PlaybackTrace.shared.mark(started ? "pip: started" : "pip: stopped")
                if !started { self.onPiPRestore?() }
                self.onPiPChange?(started)
            }
        }
        onPiPReady?()
    }

    /// The Mac's PiP reports its own start and stop; nothing to reconcile.
    func reconcilePiP() {}

    // MARK: display layer health

    enum LayerHealth {
        case fine
        case flushed
        case failed(String)
    }

    private var displayLayer: AVSampleBufferDisplayLayer? {
        guard let root = view.layer else { return nil }
        var found: AVSampleBufferDisplayLayer?
        var stack = [root]
        while let layer = stack.popLast() {
            if let display = layer as? AVSampleBufferDisplayLayer { found = display }
            stack.append(contentsOf: (layer.sublayers ?? []).reversed())
        }
        return found
    }

    /// A failed layer drops every frame libVLC hands it; flush it when that brings the decoder back.
    func checkDisplayLayer() -> LayerHealth {
        guard let layer = displayLayer else { return .fine }
        let renderer = layer.sampleBufferRenderer
        guard renderer.status == .failed else { return .fine }
        objc_sync_enter(layer)
        defer { objc_sync_exit(layer) }
        guard renderer.status == .failed else { return .fine }
        if renderer.requiresFlushToResumeDecoding {
            renderer.flush()
            return .flushed
        }
        return .failed(renderer.error?.localizedDescription ?? "no error given")
    }

    // MARK: holding the picture

    /// The Mac keeps the video output running while the app is in the background, so there is nothing to hold.
    func coverPicture() {}
    func uncover(animated: Bool = true) {}

    /// The second subtitle line is drawn by the player screen; Mac PiP shows the picture only.
    func setSecondarySubtitle(_ text: String?) {}

    // MARK: placement

    func attach(inline host: NSView) {
        inlineHost = host
        place()
    }

    /// There is no separate TV window on the Mac; AirPlay mirrors or extends the desktop.
    func attach(external host: NSView?) {}

    private func place() {
        guard let target = inlineHost, view.superview !== target else { return }
        view.removeFromSuperview()
        view.frame = target.bounds
        target.addSubview(view)
    }
}

/// What Picture in Picture's own play, pause and skip buttons drive.
private final class PiPMediaControls: NSObject, VLCPictureInPictureMediaControlling {
    private weak var player: VLCMediaPlayer?
    var onPlay: (() -> Void)?
    var onPause: (() -> Void)?

    init(player: VLCMediaPlayer) { self.player = player }

    func play() {
        if let onPlay { onPlay() } else { player?.play() }
    }

    func pause() {
        if let onPause { onPause() } else { player?.pause() }
    }

    func seek(by offset: Int64, completion: (() -> Void)!) {
        guard let player else { completion?(); return }
        _ = player.jump(withOffset: Int32(offset), completion: completion)
    }

    func mediaLength() -> Int64 { player?.media?.length.value?.int64Value ?? 0 }
    func mediaTime() -> Int64 { player?.time.value?.int64Value ?? 0 }
    func isMediaSeekable() -> Bool { player?.isSeekable ?? false }
    func isMediaPlaying() -> Bool { player?.isPlaying ?? false }
}

/// The view the video sits in; it never takes clicks, so the player screen's gestures get them.
private final class VideoHostView: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        layer?.masksToBounds = true
        autoresizesSubviews = true
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override var mouseDownCanMoveWindow: Bool { false }
}

/// The video area on the player screen.
struct VideoSurface: NSViewRepresentable {
    let output: VideoOutput

    func makeNSView(context: Context) -> NSView {
        let host = VideoHostView(frame: .zero)
        output.attach(inline: host)
        return host
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

/// The Mac has no TV scene: AirPlay to a TV mirrors or extends the desktop, and the player window goes with it.
@MainActor
final class ExternalDisplay: ObservableObject {
    static let shared = ExternalDisplay()

    @Published private(set) var isConnected = false

    func claim() -> NSView? { nil }
    func release() {}
}
#endif
