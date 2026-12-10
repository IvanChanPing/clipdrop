import AVFoundation
import SwiftUI
import UIKit

/// Purpose: present Apple's camera QR decoder for the full app's Scan QR connection flow.
/// Invocation: ParentHomeView's Scan QR sheet; Cancel dismisses without changing hidden fields.
/// Contract: one decoded text or fixed camera error, delivered on main; ParentHomeView owns Connect.
/// Visual: camera preview under a Scan QR navigation bar, Cancel at leading edge and instruction below.
/// Verification: source review here; permission, scanning and dismissal need an iPhone camera.
struct QRScanView: View {
    let onScan: (String) -> Void
    let onError: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack {
                QRScanCamera(onScan: onScan, onError: onError)
                Text("Point the camera at the Android connection QR code.").padding()
            }
            .navigationTitle("Scan QR")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

/// Purpose: host the native camera controller without introducing another scanner dependency.
/// Invocation: QRScanView body. Contract: SwiftUI owns controller teardown; callbacks stay on main.
/// Verification: lifecycle and callbacks source-reviewed; native execution requires iOS.
private struct QRScanCamera: UIViewControllerRepresentable {
    let onScan: (String) -> Void
    let onError: (String) -> Void

    func makeUIViewController(context: Context) -> QRScanController {
        QRScanController(onScan: onScan, onError: onError)
    }

    func updateUIViewController(_ controller: QRScanController, context: Context) {}

    static func dismantleUIViewController(_ controller: QRScanController, coordinator: ()) {
        controller.stop()
    }
}

/// Purpose: own video-only capture and return the first readable QR payload.
/// Invocation: the Scan QR sheet's representable; authorization begins only after presentation.
/// Contract: configuration/start/stop and metadata run on one serial queue; UI/callbacks on main.
/// Main-queue visibility/completion gates reject late authorization and metadata after dismissal.
/// Runtime failures surface fixed text, never raw errors, credentials or camera frames in logs.
/// Visual: black-backed, aspect-fill live camera preview, resized/rotated with the sheet.
/// Verification: source-reviewed for denial, absence, duplicate callbacks and teardown; no iOS build here.
private final class QRScanController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    private let session = AVCaptureSession()
    private let captureQueue = DispatchQueue(label: "clipdrop.qr.capture")
    private var preview: AVCaptureVideoPreviewLayer?
    private var runtimeObserver: NSObjectProtocol?
    private var visible = false
    private var completed = false
    private var configured = false // Capture-queue owned; all other flags are main-queue owned.
    private let onScan: (String) -> Void
    private let onError: (String) -> Void

    init(onScan: @escaping (String) -> Void, onError: @escaping (String) -> Void) {
        self.onScan = onScan
        self.onError = onError
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("QRScanController requires callbacks") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        view.layer.addSublayer(layer)
        preview = layer
        runtimeObserver = NotificationCenter.default.addObserver(
            forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: .main
        ) { [weak self] _ in
            self?.finish(error: "The camera could not scan. Close Scan QR and try again.")
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview?.frame = view.bounds
        if let connection = preview?.connection, connection.isVideoOrientationSupported,
           let orientation = view.window?.windowScene?.interfaceOrientation {
            switch orientation {
            case .portrait: connection.videoOrientation = .portrait
            case .portraitUpsideDown: connection.videoOrientation = .portraitUpsideDown
            case .landscapeLeft: connection.videoOrientation = .landscapeLeft
            case .landscapeRight: connection.videoOrientation = .landscapeRight
            default: break
            }
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        visible = true
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: start()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self, self.visible, !self.completed else { return }
                    if granted { self.start() } else { self.permissionDenied() }
                }
            }
        default: permissionDenied()
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stop()
    }

    func stop() {
        visible = false
        captureQueue.async { [self] in
            if session.isRunning { session.stopRunning() }
        }
    }

    private func permissionDenied() {
        finish(error: "Camera access is required to scan QR codes. Allow Camera for ClipDrop in Settings, then scan again.")
    }

    private func start() {
        guard visible, !completed else { return }
        captureQueue.async { [self] in
            if !configured {
                guard let camera = AVCaptureDevice.default(for: .video),
                      let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input) else {
                    reportCameraError()
                    return
                }
                session.beginConfiguration()
                session.addInput(input)
                let output = AVCaptureMetadataOutput()
                guard session.canAddOutput(output) else {
                    session.commitConfiguration()
                    reportCameraError()
                    return
                }
                session.addOutput(output)
                guard output.availableMetadataObjectTypes.contains(.qr) else {
                    session.commitConfiguration()
                    reportCameraError()
                    return
                }
                output.setMetadataObjectsDelegate(self, queue: captureQueue)
                output.metadataObjectTypes = [.qr]
                session.commitConfiguration()
                configured = true
            }
            session.startRunning()
        }
    }

    private func reportCameraError() {
        DispatchQueue.main.async { [weak self] in
            self?.finish(error: "A QR-capable camera is unavailable. Close Scan QR and try again on an iPhone with a camera.")
        }
    }

    private func finish(error: String) {
        guard visible, !completed else { return }
        completed = true
        stop()
        onError(error)
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        guard let text = metadataObjects.compactMap({ ($0 as? AVMetadataMachineReadableCodeObject)?.stringValue }).first else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.visible, !self.completed else { return }
            self.completed = true
            self.stop()
            self.onScan(text)
        }
    }

    deinit {
        if let runtimeObserver { NotificationCenter.default.removeObserver(runtimeObserver) }
    }
}
