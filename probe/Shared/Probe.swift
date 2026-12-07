// Probe.swift — runs the App Clip restriction checks and the share-sheet save test.
// Same code runs in ProbeHost (normal app, the control) and ProbeClip (App Clip), so any difference
// between the two result sets is what the App Clip sandbox changes. Every result line is shown on
// screen (UI test reads it), NSLogged, and uploaded to the box imelog collector.
import SwiftUI
import UIKit
import Photos
import Contacts

@MainActor
final class Probe: ObservableObject {
    @Published var lines: [String] = []
    @Published var done = false
    @Published var shareResult = ""
    let role: String
    static let groupID = "group.com.example.clipprobe"

    init(role: String) { self.role = role }

    func add(_ line: String) {
        lines.append(line)
        NSLog("PROBE %@ %@", role, line)
    }

    func run() async {
        add("role=\(role) bundle=\(Bundle.main.bundleIdentifier ?? "?") hasNSAppClip=\(Bundle.main.object(forInfoDictionaryKey: "NSAppClip") != nil) ios=\(UIDevice.current.systemVersion)")

        add("photos.addOnly.status.before=\(Self.name(PHPhotoLibrary.authorizationStatus(for: .addOnly)))")
        let addOnly = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        add("photos.addOnly.request=\(Self.name(addOnly))")

        let image = Self.testImage()
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }
            add("photos.performChanges.save=OK")
        } catch {
            add("photos.performChanges.save=ERROR \(Self.describe(error))")
        }
        add("photos.UIImageWriteToSavedPhotosAlbum=\(await ImageSaver.save(image))")

        let readWrite = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        add("photos.readWrite.request=\(Self.name(readWrite))")
        add("photos.fetchAssets.count=\(PHAsset.fetchAssets(with: .image, options: nil).count)")

        add("contacts.status.raw=\(CNContactStore.authorizationStatus(for: .contacts).rawValue)")

        if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.groupID) {
            let file = url.appendingPathComponent("probe-\(role).txt")
            do {
                try "hello from \(role)".write(to: file, atomically: true, encoding: .utf8)
                let back = try String(contentsOf: file, encoding: .utf8)
                let files = (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
                add("appgroup.write=OK readback='\(back)' files=\(files.sorted()) path=\(url.path)")
            } catch {
                add("appgroup.write=ERROR \(Self.describe(error))")
            }
        } else {
            add("appgroup.container=nil")
        }

        if let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            let file = docs.appendingPathComponent("probe.txt")
            do {
                try "x".write(to: file, atomically: true, encoding: .utf8)
                add("documents.write=OK")
            } catch {
                add("documents.write=ERROR \(Self.describe(error))")
            }
        }

        done = true
        Uploader.post(role: role, body: lines.joined(separator: "\n"))
    }

    /// Opens the system share sheet with a test image; the UI test then looks for "Save Image".
    func share() {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first,
              let root = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController
                ?? scene.windows.first?.rootViewController else {
            add("share=NO_ROOT_VC")
            return
        }
        let sheet = UIActivityViewController(activityItems: [Self.testImage()], applicationActivities: nil)
        sheet.completionWithItemsHandler = { [weak self] type, completed, _, error in
            Task { @MainActor in
                guard let self else { return }
                let result = "share.result type=\(type?.rawValue ?? "nil") completed=\(completed) error=\(error.map { Probe.describe($0) } ?? "nil")"
                self.add(result)
                self.add("photos.fetchAssets.count.afterShare=\(PHAsset.fetchAssets(with: .image, options: nil).count)")
                self.shareResult = result
                Uploader.post(role: self.role, body: self.lines.joined(separator: "\n"))
            }
        }
        var top = root
        while let next = top.presentedViewController { top = next }
        add("share=PRESENTING")
        top.present(sheet, animated: true)
    }

    static func testImage() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 120, height: 120)).image { ctx in
            UIColor.systemRed.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 120, height: 120))
        }
    }

    /// Pure formatter (touches no Probe state) → nonisolated so the UIKit save callback can call it.
    nonisolated static func describe(_ error: Error) -> String {
        let ns = error as NSError
        return "\(ns.domain) \(ns.code) \(ns.localizedDescription)"
    }

    static func name(_ status: PHAuthorizationStatus) -> String {
        switch status {
        case .notDetermined: return "notDetermined"
        case .restricted: return "restricted"
        case .denied: return "denied"
        case .authorized: return "authorized"
        case .limited: return "limited"
        @unknown default: return "unknown(\(status.rawValue))"
        }
    }
}

/// UIImageWriteToSavedPhotosAlbum wrapper with a 15 s timeout (the callback may never fire if blocked).
final class ImageSaver: NSObject {
    private static var inFlight: [ImageSaver] = []
    private var continuation: CheckedContinuation<String, Never>?

    @MainActor
    static func save(_ image: UIImage) async -> String {
        let saver = ImageSaver()
        inFlight.append(saver)
        let result = await withCheckedContinuation { (cont: CheckedContinuation<String, Never>) in
            saver.continuation = cont
            UIImageWriteToSavedPhotosAlbum(image, saver,
                                           #selector(ImageSaver.image(_:didFinishSavingWithError:contextInfo:)), nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 15) { saver.finish("TIMEOUT") }
        }
        inFlight.removeAll { $0 === saver }
        return result
    }

    @objc func image(_ image: UIImage, didFinishSavingWithError error: Error?, contextInfo: UnsafeRawPointer?) {
        finish(error.map { "ERROR \(Probe.describe($0))" } ?? "OK")
    }

    private func finish(_ value: String) {
        continuation?.resume(returning: value)
        continuation = nil
    }
}

/// Fire-and-forget upload of the result lines to the box collector (read with curl on the box).
enum Uploader {
    static func post(role: String, body: String) {
        guard let url = URL(string: "https://204-168-163-118.sslip.io/imelog/clipdrop-probe") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("gh-sim-\(role)", forHTTPHeaderField: "X-Device")
        request.httpBody = String(body.prefix(20_000)).data(using: .utf8)
        URLSession.shared.dataTask(with: request).resume()
    }
}

struct ProbeView: View {
    @StateObject var probe: Probe

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("Probe: \(probe.role)").font(.headline)
                Button("Share test image") { probe.share() }
                    .accessibilityIdentifier("share-image")
                if probe.done {
                    Text("done").accessibilityIdentifier("probe-done")
                }
                if !probe.shareResult.isEmpty {
                    Text(probe.shareResult).accessibilityIdentifier("share-done")
                }
                Text(probe.lines.joined(separator: "\n"))
                    .font(.system(size: 10, design: .monospaced))
                    .accessibilityIdentifier("results")
            }
            .padding()
        }
        .task { await probe.run() }
    }
}
