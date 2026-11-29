import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

// What differs between the iPhone and iPad app and the Mac app, in one place, so the screens themselves stay shared.

#if os(iOS)
typealias PlatformImage = UIImage
typealias PlatformFont = UIFont
typealias PlatformColor = UIColor

extension Image {
    init(platformImage: UIImage) { self.init(uiImage: platformImage) }
}

extension UIImage {
    /// Bytes the decoded bitmap takes, for cache costs.
    var decodedCost: Int { (cgImage?.bytesPerRow ?? 0) * (cgImage?.height ?? 0) }
}
#else
typealias PlatformImage = NSImage
typealias PlatformFont = NSFont
typealias PlatformColor = NSColor

extension Image {
    init(platformImage: NSImage) { self.init(nsImage: platformImage) }
}

extension NSImage {
    /// A bitmap shown at its pixel size; every image here is drawn resizable, so the point size doesn't matter.
    convenience init(cgImage: CGImage) {
        self.init(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }

    var decodedCost: Int {
        guard let cg = cgImage(forProposedRect: nil, context: nil, hints: nil) else { return 0 }
        return cg.bytesPerRow * cg.height
    }
}
#endif

extension Color {
    /// The window's own background, for text on a primary-coloured fill.
    static var platformBackground: Color {
        #if os(iOS)
        Color(uiColor: .systemBackground)
        #else
        Color(nsColor: .windowBackgroundColor)
        #endif
    }
}

/// The word for pressing something on screen, in the few places the interface explains itself.
enum Pointer {
    #if os(iOS)
    static let tap = "Tap"
    static let menuGesture = "touch and hold"
    #else
    static let tap = "Click"
    static let menuGesture = "Control-click"
    #endif
}

// MARK: - Clipboard

enum Pasteboard {
    static func copy(_ string: String) {
        #if os(iOS)
        UIPasteboard.general.string = string
        #else
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(string, forType: .string)
        #endif
    }

    static func copy(_ url: URL) {
        #if os(iOS)
        UIPasteboard.general.url = url
        #else
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([url as NSURL])
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
        #endif
    }
}

// MARK: - App state

/// Whether the app is on screen. A Mac app's windows keep drawing whether or not it's frontmost, so on the Mac
/// it is always active and never in the background.
@MainActor
enum AppActivity {
    static var isActive: Bool {
        #if os(iOS)
        UIApplication.shared.applicationState == .active
        #else
        true
        #endif
    }

    static var isInBackground: Bool {
        #if os(iOS)
        UIApplication.shared.applicationState == .background
        #else
        false
        #endif
    }
}

/// Keeps the screen on while a video plays.
@MainActor
enum IdleSleep {
    #if os(macOS)
    private static var activity: NSObjectProtocol?
    #endif

    static func prevent(_ on: Bool) {
        #if os(iOS)
        UIApplication.shared.isIdleTimerDisabled = on
        #else
        if on, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options: [.idleDisplaySleepDisabled, .userInitiated],
                                                             reason: "Playing a video")
        } else if !on, let a = activity {
            ProcessInfo.processInfo.endActivity(a)
            activity = nil
        }
        #endif
    }
}

// MARK: - Storage

/// The app's folders. On iOS they're the app's own container; the Mac app isn't sandboxed, so its folders sit
/// inside the user's Library under the app's bundle identifier rather than loose beside every other app's.
enum AppDirectory {
    static let support = scoped(.applicationSupportDirectory)
    static let caches = scoped(.cachesDirectory)

    private static func scoped(_ directory: FileManager.SearchPathDirectory) -> URL {
        let base = FileManager.default.urls(for: directory, in: .userDomainMask)[0]
        #if os(macOS)
        let url = base.appendingPathComponent(Bundle.main.bundleIdentifier ?? "com.simonfalke.TorrentStream", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
        #else
        return base
        #endif
    }
}

// MARK: - Player

/// Closes the player from inside it (Done, Close). The Mac's player window sets it; on iOS, where the player is a
/// full-screen cover, there's none and `dismiss` does it.
struct ClosePlayerAction {
    let action: () -> Void
    func callAsFunction() { action() }
}

private struct ClosePlayerKey: EnvironmentKey {
    static let defaultValue: ClosePlayerAction? = nil
}

extension EnvironmentValues {
    var closePlayer: ClosePlayerAction? {
        get { self[ClosePlayerKey.self] }
        set { self[ClosePlayerKey.self] = newValue }
    }
}

// MARK: - Layout

extension ToolbarItemPlacement {
    /// The trailing end of the navigation bar on iOS; the toolbar's primary place on the Mac.
    static var trailingBar: ToolbarItemPlacement {
        #if os(iOS)
        .topBarTrailing
        #else
        .primaryAction
        #endif
    }
}

extension View {
    /// A small title in the bar on iOS; the Mac's title is always in the toolbar.
    func inlineNavigationTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    /// A field for an address: the URL keyboard, no automatic capitals.
    func urlEntry() -> some View {
        #if os(iOS)
        keyboardType(.URL).textInputAutocapitalization(.never)
        #else
        self
        #endif
    }

    /// The grouped list of iOS Settings; the Mac's inset list.
    func groupedList() -> some View {
        #if os(iOS)
        listStyle(.insetGrouped)
        #else
        listStyle(.inset)
        #endif
    }

    /// A sheet on the Mac is sized by its content, which a list or form doesn't give; this gives it a size.
    func sheetSize(width: CGFloat = 520, height: CGFloat = 560) -> some View {
        #if os(macOS)
        frame(minWidth: width, idealWidth: width, minHeight: height, idealHeight: height)
        #else
        self
        #endif
    }

    /// The status bar and Home indicator go away with the player's controls.
    func playerSystemOverlays(hidden: Bool) -> some View {
        #if os(iOS)
        statusBarHidden(hidden).persistentSystemOverlays(.hidden)
        #else
        self
        #endif
    }

    /// The player, full screen over everything on iOS, and in its own window on the Mac (see `PlayerPresenter`).
    func playerCover<Item: Identifiable, Content: View>(item: Binding<Item?>, onDismiss: (() -> Void)? = nil,
                                                       @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        #if os(iOS)
        fullScreenCover(item: item, onDismiss: onDismiss, content: content)
        #else
        modifier(PlayerWindowCover(item: item, onDismiss: onDismiss, content: content))
        #endif
    }
}
