#if os(macOS)
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import TorrentKit

/// The Mac app: the library in one window, each video in a window of its own, Settings in the app menu, and
/// magnet links and .torrent files opened from anywhere (Finder, the browser, the Dock, the File menu, or dropped
/// on the window).
@main
struct TorrentStreamMacApp: App {
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var appDelegate
    @StateObject private var model: AppModel
    @StateObject private var shows: ShowsModel
    @StateObject private var downloads: DownloadsModel
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let m = AppModel()
        let s = ShowsModel(app: m)
        let d = DownloadsModel(app: m, shows: s)
        s.downloads = d
        _model = StateObject(wrappedValue: m)
        _shows = StateObject(wrappedValue: s)
        _downloads = StateObject(wrappedValue: d)
        URLCache.shared = URLCache(memoryCapacity: 50_000_000, diskCapacity: 300_000_000)
        MacAppState.shared.model = m
    }

    var body: some Scene {
        Window("TorrentStream", id: MacAppState.mainWindowID) {
            RootView()
                .environmentObject(model)
                .environmentObject(shows)
                .environmentObject(downloads)
                .onOpenURL { MacAppState.shared.open($0) }
                .frame(minWidth: 760, minHeight: 520)
        }
        .defaultSize(width: 1280, height: 820)
        .commands {
            FileCommands()
            PlaybackCommands()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            model.refreshStorage()
            model.trimCache()
        }

        Window("Player", id: PlayerPresenter.windowID) {
            PlayerWindowRoot()
                .environmentObject(model)
                .environmentObject(shows)
                .environmentObject(downloads)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 720)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .commandsRemoved()

        Settings {
            SettingsView()
                .environmentObject(model)
                .environmentObject(shows)
                .environmentObject(downloads)
        }
    }
}

final class MacAppDelegate: NSObject, NSApplicationDelegate {
    /// Held for as long as the app runs: App Nap would otherwise slow transfers to a crawl whenever no window of
    /// the app is in front, and macOS could quit the app once its last window closes while downloads run.
    private var activity: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep],
                                                         reason: "Streaming and downloading torrents")
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        MainActor.assumeIsolated {
            for url in urls { MacAppState.shared.open(url) }
        }
    }

    /// Downloads carry on with the window closed; the Dock icon brings it back.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { MainActor.assumeIsolated { MacAppState.shared.showMain() } }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated {
            PlayerPresenter.shared.windowClosed()
            MacAppState.shared.model?.client.applicationDidEnterBackground()
        }
    }
}

/// What the menus and the app delegate reach the main window through.
@MainActor
final class MacAppState: ObservableObject {
    static let shared = MacAppState()
    static let mainWindowID = "main"

    @Published var addingLink = false
    @Published var openingTorrent = false
    weak var model: AppModel?
    /// Set by the main window once it's up; reopens it after it was closed.
    var openMainWindow: (() -> Void)?
    private var pending: [URL] = []
    private var lastOpened: (url: URL, at: Date)?

    /// A magnet link or .torrent file opened from outside the app. Both the app delegate and SwiftUI may pass on
    /// the same one, so a repeat within a moment is ignored.
    func open(_ url: URL) {
        if let last = lastOpened, last.url == url, Date().timeIntervalSince(last.at) < 2 { return }
        lastOpened = (url, Date())
        guard let model else {
            pending.append(url)
            return
        }
        for p in pending { model.handleOpen(url: p) }
        pending = []
        showMain()
        model.handleOpen(url: url)
    }

    func showMain() {
        openMainWindow?()
        NSApp.activate()
    }
}

// MARK: - Menus

private struct FileCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Open Magnet Link…") {
                openWindow(id: MacAppState.mainWindowID)
                MacAppState.shared.addingLink = true
            }
            .keyboardShortcut("l")
            Button("Open Torrent File…") {
                openWindow(id: MacAppState.mainWindowID)
                MacAppState.shared.openingTorrent = true
            }
            .keyboardShortcut("o")
        }
    }
}

/// What the Playback menu does to the video in the front window.
struct PlayerActions {
    var isPlaying: Bool
    var togglePlay: () -> Void
    var seek: (_ forward: Bool) -> Void
    /// "Skip Intro" and the like, while there is something to skip.
    var skipTitle: String?
    var skip: () -> Void
    var hasNext: Bool
    var next: () -> Void
    var tracks: () -> Void
    var chapters: (() -> Void)?
    var episodes: (() -> Void)?
    var isFilled: Bool
    var toggleFill: (() -> Void)?
    var pictureInPicture: (() -> Void)?
    var isFullScreen: Bool
}

private struct PlayerActionsKey: FocusedValueKey {
    typealias Value = PlayerActions
}

extension FocusedValues {
    var playerActions: PlayerActions? {
        get { self[PlayerActionsKey.self] }
        set { self[PlayerActionsKey.self] = newValue }
    }
}

/// Single keys, as in every Mac video player: Space plays and pauses, the arrow keys go back and forward. They're
/// live only while a video's window is in front with nothing open over it, so typing elsewhere is never caught.
private struct PlaybackCommands: Commands {
    @FocusedValue(\.playerActions) private var actions

    var body: some Commands {
        CommandMenu("Playback") {
            Button(actions?.isPlaying == true ? "Pause" : "Play") { actions?.togglePlay() }
                .keyboardShortcut(.space, modifiers: [])
                .disabled(actions == nil)
            Button("Back 10 Seconds") { actions?.seek(false) }
                .keyboardShortcut(.leftArrow, modifiers: [])
                .disabled(actions == nil)
            Button("Forward 10 Seconds") { actions?.seek(true) }
                .keyboardShortcut(.rightArrow, modifiers: [])
                .disabled(actions == nil)
            Divider()
            Button(actions?.skipTitle ?? "Skip") { actions?.skip() }
                .keyboardShortcut("s", modifiers: [])
                .disabled(actions?.skipTitle == nil)
            Button("Next Episode") { actions?.next() }
                .keyboardShortcut("n", modifiers: [])
                .disabled(actions?.hasNext != true)
            Divider()
            Button("Audio & Subtitles") { actions?.tracks() }
                .keyboardShortcut("a", modifiers: [])
                .disabled(actions == nil)
            Button("Chapters") { actions?.chapters?() }
                .keyboardShortcut("c", modifiers: [])
                .disabled(actions?.chapters == nil)
            Button("Episodes") { actions?.episodes?() }
                .keyboardShortcut("e", modifiers: [])
                .disabled(actions?.episodes == nil)
            Divider()
            Button(actions?.isFilled == true ? "Fit to Window" : "Fill Window") { actions?.toggleFill?() }
                .disabled(actions?.toggleFill == nil)
            Button("Picture in Picture") { actions?.pictureInPicture?() }
                .keyboardShortcut("p", modifiers: [])
                .disabled(actions?.pictureInPicture == nil)
            Button(actions?.isFullScreen == true ? "Exit Full Screen" : "Full Screen") {
                PlayerPresenter.shared.toggleFullScreen()
            }
            .keyboardShortcut("f", modifiers: [])
            .disabled(actions == nil)
        }
    }
}

// MARK: - Main window

/// Magnet links and .torrent files from the File menu, or dropped on the window.
struct MacOpenHandling: ViewModifier {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var state = MacAppState.shared
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content
            .onAppear {
                let open = openWindow
                state.openMainWindow = { open(id: MacAppState.mainWindowID) }
            }
            .sheet(isPresented: $state.addingLink) { AddLinkView() }
            .fileImporter(isPresented: $state.openingTorrent, allowedContentTypes: [.torrent, .data], allowsMultipleSelection: true) { result in
                switch result {
                case .success(let urls):
                    for url in urls { _ = model.addTorrentFile(at: url) }
                case .failure(let error):
                    model.errorMessage = error.localizedDescription
                }
            }
            .dropDestination(for: URL.self) { urls, _ in
                let usable = urls.filter { $0.scheme?.lowercased() == "magnet" || ($0.isFileURL && $0.pathExtension.lowercased() == "torrent") }
                for url in usable { model.handleOpen(url: url) }
                return !usable.isEmpty
            }
    }
}

// MARK: - Player window

/// The player's window. Screens that play something hand the player to it (see `View.playerCover`) and get told
/// when it closes, as a full-screen cover would on iOS. One video plays at a time: starting another replaces it.
@MainActor
final class PlayerPresenter: ObservableObject {
    static let shared = PlayerPresenter()
    static let windowID = "player"

    struct Presentation {
        let id = UUID()
        let content: AnyView
        let onClose: () -> Void
    }

    @Published private(set) var current: Presentation?
    @Published private(set) var isFullScreen = false
    private(set) weak var window: NSWindow?
    private var observers: [NSObjectProtocol] = []
    private var fittedAspect: CGSize?

    func present(_ content: AnyView, onClose: @escaping () -> Void) -> UUID {
        let replaced = current
        let p = Presentation(content: content, onClose: onClose)
        current = p
        replaced?.onClose()
        setTitlebarVisible(true)
        return p.id
    }

    /// Takes a presentation down, if it's still the one showing.
    func dismiss(_ id: UUID) {
        guard let p = current, p.id == id else { return }
        current = nil
        p.onClose()
    }

    /// Done or Close in the player.
    func close() {
        if let window, window.isVisible { window.close() } else { windowClosed() }
    }

    func windowClosed() {
        fittedAspect = nil
        guard let p = current else { return }
        current = nil
        p.onClose()
    }

    func adopt(_ window: NSWindow) {
        guard self.window !== window else { return }
        self.window = window
        window.collectionBehavior.insert(.fullScreenPrimary)
        window.backgroundColor = .black
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = false
        observers.forEach(NotificationCenter.default.removeObserver)
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: NSWindow.didEnterFullScreenNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.isFullScreen = true
                    self?.setTitlebarVisible(true)
                }
            },
            center.addObserver(forName: NSWindow.didExitFullScreenNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.isFullScreen = false }
            },
            // However it closes (its close button, ⌘W, Done), the video stops with it.
            center.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.windowClosed() }
            },
        ]
        isFullScreen = window.styleMask.contains(.fullScreen)
        // Opened from somewhere other than a screen that plays something: there's nothing to show.
        if current == nil { DispatchQueue.main.async { window.close() } }
    }

    func toggleFullScreen() {
        window?.toggleFullScreen(nil)
    }

    func exitFullScreen() {
        if isFullScreen { window?.toggleFullScreen(nil) }
    }

    /// The window's buttons come and go with the player's controls, so nothing sits over the picture.
    func setTitlebarVisible(_ visible: Bool) {
        guard let bar = window?.standardWindowButton(.closeButton)?.superview else { return }
        let alpha: CGFloat = visible || isFullScreen ? 1 : 0
        guard bar.alphaValue != alpha else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            bar.animator().alphaValue = alpha
        }
    }

    /// Shapes the window to the video once its size is known, so there are no black bars, and keeps that shape
    /// as it's resized.
    func fit(to video: CGSize) {
        guard let window, video.width > 0, video.height > 0 else { return }
        let aspect = CGSize(width: video.width, height: video.height)
        guard fittedAspect != aspect else { return }
        fittedAspect = aspect
        window.contentAspectRatio = aspect
        guard !isFullScreen, let screen = window.screen ?? NSScreen.main else { return }
        let visible = screen.visibleFrame
        let current = window.contentLayoutRect.size
        var width = current.width
        var height = width * aspect.height / aspect.width
        if height > visible.height * 0.95 {
            height = visible.height * 0.95
            width = height * aspect.width / aspect.height
        }
        var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: CGSize(width: width, height: height)))
        frame.origin = CGPoint(x: window.frame.midX - frame.width / 2, y: window.frame.maxY - frame.height)
        frame.origin.y = max(visible.minY, frame.origin.y)
        window.setFrame(frame, display: true, animate: true)
    }

    /// Whether the pointer is over the player and its window is in front, so hiding the cursor hides only ours.
    var ownsPointer: Bool {
        guard let window, window.isKeyWindow else { return false }
        return window.frame.contains(NSEvent.mouseLocation)
    }
}

struct PlayerWindowRoot: View {
    @ObservedObject private var presenter = PlayerPresenter.shared

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let p = presenter.current {
                p.content
                    .environment(\.closePlayer, ClosePlayerAction { presenter.close() })
                    .id(p.id)
            }
        }
        .frame(minWidth: 480, minHeight: 270)
        .background(WindowReader { presenter.adopt($0) })
        .onChange(of: presenter.current?.id) { _, id in
            guard id == nil else { return }
            // After the current event: this may be the window closing already.
            DispatchQueue.main.async {
                if presenter.current == nil, let window = presenter.window, window.isVisible { window.close() }
            }
        }
        .onDisappear { presenter.windowClosed() }
        .preferredColorScheme(.dark)
    }
}

/// `View.playerCover` on the Mac.
struct PlayerWindowCover<Item: Identifiable, Cover: View>: ViewModifier {
    @Binding var item: Item?
    let onDismiss: (() -> Void)?
    let content: (Item) -> Cover
    @Environment(\.openWindow) private var openWindow
    @State private var token: UUID?

    func body(content view: Content) -> some View {
        view.onChange(of: item?.id) { _, id in
            if let item, id != nil {
                let binding = $item
                let onDismiss = self.onDismiss
                token = PlayerPresenter.shared.present(AnyView(content(item))) {
                    binding.wrappedValue = nil
                    onDismiss?()
                }
                openWindow(id: PlayerPresenter.windowID)
            } else if let t = token {
                token = nil
                PlayerPresenter.shared.dismiss(t)
            }
        }
    }
}

/// Hands over the window a view is in.
struct WindowReader: NSViewRepresentable {
    let onWindow: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView { Reader(onWindow) }
    func updateNSView(_ nsView: NSView, context: Context) {}

    final class Reader: NSView {
        private let onWindow: (NSWindow) -> Void

        init(_ onWindow: @escaping (NSWindow) -> Void) {
            self.onWindow = onWindow
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { return nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { onWindow(window) }
        }
    }
}
#endif
