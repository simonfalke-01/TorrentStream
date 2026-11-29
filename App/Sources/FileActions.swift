import SwiftUI
#if os(iOS)
import UIKit
import Photos
#else
import AppKit
#endif
import TorrentKit

#if os(iOS)
/// "Save to Files": exports copies of finished files through the system document picker.
struct DocumentExporter: UIViewControllerRepresentable {
    let urls: [URL]
    var onComplete: (Bool) -> Void = { _ in }

    func makeCoordinator() -> Coordinator { Coordinator(onComplete: onComplete) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forExporting: urls, asCopy: true)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ vc: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onComplete: (Bool) -> Void
        init(onComplete: @escaping (Bool) -> Void) { self.onComplete = onComplete }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { onComplete(true) }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { onComplete(false) }
    }
}
#endif

/// Files waiting to be exported; drives the `.sheet(item:)` that shows `DocumentExporter`.
struct ExportItem: Identifiable {
    let id = UUID()
    let urls: [URL]
}

extension View {
    /// Presents the system "Save to Files" picker for `item` and confirms when it finishes.
    func exportSheet(_ item: Binding<ExportItem?>) -> some View {
        modifier(ExportSheet(item: item))
    }
}

#if os(iOS)
private struct ExportSheet: ViewModifier {
    @EnvironmentObject var model: AppModel
    @Binding var item: ExportItem?

    func body(content: Content) -> some View {
        content.sheet(item: $item) { e in
            DocumentExporter(urls: e.urls) { ok in
                if ok { model.showToast(e.urls.count == 1 ? "Saved to Files" : "Saved \(e.urls.count) files to Files", systemImage: "folder") }
            }
            .ignoresSafeArea()
        }
    }
}
#else
/// "Save a Copy…": the save panel for one file, a folder chooser for several; the copy runs off the main thread,
/// since a video is gigabytes.
private struct ExportSheet: ViewModifier {
    @EnvironmentObject var model: AppModel
    @Binding var item: ExportItem?

    func body(content: Content) -> some View {
        content.onChange(of: item?.id) { _, id in
            guard id != nil, let e = item else { return }
            item = nil
            export(e.urls)
        }
    }

    private func export(_ urls: [URL]) {
        var targets: [(from: URL, to: URL)] = []
        if urls.count == 1, let url = urls.first {
            let panel = NSSavePanel()
            panel.nameFieldStringValue = url.lastPathComponent
            panel.canCreateDirectories = true
            guard panel.runModal() == .OK, let dest = panel.url else { return }
            targets = [(url, dest)]
        } else {
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.canCreateDirectories = true
            panel.prompt = "Save Here"
            panel.message = "Choose where to save \(urls.count) videos."
            guard panel.runModal() == .OK, let folder = panel.url else { return }
            targets = urls.map { ($0, folder.appendingPathComponent($0.lastPathComponent)) }
        }
        let count = targets.count
        let model = self.model
        Task.detached(priority: .userInitiated) {
            var failure: String?
            for t in targets {
                do {
                    if FileManager.default.fileExists(atPath: t.to.path) { try FileManager.default.removeItem(at: t.to) }
                    try FileManager.default.copyItem(at: t.from, to: t.to)
                } catch {
                    failure = error.localizedDescription
                }
            }
            await MainActor.run {
                if let failure {
                    model.errorMessage = failure
                } else {
                    model.showToast(count == 1 ? "Saved a copy" : "Saved \(count) copies", systemImage: "folder")
                }
            }
        }
    }
}
#endif

/// Long-press actions for one episode or movie file.
struct EpisodeMenu: View {
    @EnvironmentObject var model: AppModel
    let item: LibraryItem
    let file: TorrentFile
    @Binding var export: ExportItem?
    let onPlay: () -> Void

    var body: some View {
        let isComplete = item.status.files.first { $0.file.index == file.index }?.isComplete ?? false

        Section {
            Button(action: onPlay) { Label("Play", systemImage: "play") }
        }
        // A fully loaded video can be kept outside the app.
        if isComplete, let url = model.localURL(item.torrent, file) {
            Section {
                #if os(iOS)
                Button { export = ExportItem(urls: [url]) } label: { Label("Save to Files", systemImage: "folder") }
                if PhotoSaver.canSave(file) {
                    Button { model.saveToPhotos(item.torrent, file) } label: { Label("Save to Photos", systemImage: "photo") }
                }
                #else
                Button { export = ExportItem(urls: [url]) } label: { Label("Save a Copy…", systemImage: "square.and.arrow.down") }
                Button { NSWorkspace.shared.activateFileViewerSelecting([url]) } label: {
                    Label("Show in Finder", systemImage: "folder")
                }
                #endif
            }
        }
        Button { model.copyStreamLink(item.torrent, file) } label: { Label("Copy Stream Link", systemImage: "link") }
    }
}

#if os(iOS)
enum PhotoSaver {
    enum SaveError: LocalizedError {
        case denied, incompatible
        var errorDescription: String? {
            switch self {
            case .denied: return "TorrentStream isn't allowed to add to your photo library. Enable it in Settings › Privacy › Photos."
            case .incompatible: return "Photos can't import this video format. Use Save to Files instead."
            }
        }
    }

    static func canSave(_ file: TorrentFile) -> Bool {
        ["mp4", "m4v", "mov"].contains(file.fileExtension)
    }

    static func save(_ url: URL) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw SaveError.denied }
        guard UIVideoAtPathIsCompatibleWithSavedPhotosAlbum(url.path) else { throw SaveError.incompatible }
        try await PHPhotoLibrary.shared().performChanges {
            _ = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
        }
    }
}
#endif
