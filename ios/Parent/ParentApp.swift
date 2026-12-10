import SwiftUI

/// Purpose: the icon-launched full app connects from typed Android fields, never a web address.
/// Invocation: ParentHomeView Connect; the App Clip keeps its separate URL lifecycle.
/// Contract: mode=recv uses the shared sender; mode=send uses the shared receiver and storage.
/// Verification: ManualInvocationTests covers construction; iOS build/UI needs a Mac.
@main
struct ParentApp: App {
    enum Route { case home, send(Invocation), receive(Invocation) }
    @State private var route: Route = .home

    var body: some Scene {
        WindowGroup {
            content
                .task { DiagLog.flush() }
        }
    }

    @ViewBuilder private var content: some View {
        switch route {
        case .home:             ParentHomeView(onConnect: connect)
        // A typed connection enters the same send chooser as the previous parent URL route.
        case .send(let inv):    ClipHomeView(invocation: inv, autoOpenPicker: false, offersInstall: false,
                                             showFilesButton: true)
        case .receive(let inv): ReceiveRootView(coordinator: Self.makeReceiveCoordinator(inv))
        }
    }

    /// Purpose: reuse the existing parent mode routing after typed validation.
    /// Invocation: home Connect callback. Contract: no network or new transfer path here;
    /// coordinators retain ownership of join/transfer results. Verification: source review.
    private func connect(_ inv: Invocation) {
        route = (inv.mode == .send) ? .receive(inv) : .send(inv)
    }

    /// The offer summary defaults and direct endpoint come from the validated typed invocation.
    private static func makeReceiveCoordinator(_ inv: Invocation) -> ReceiveCoordinator {
        ReceiveCoordinator.forInvocation(inv)
    }
}

/// Purpose: scan Android's six labelled QR values and connect without an extra tap.
/// Invocation: icon launch; Scan QR fills hidden state and invokes the retained Connect action.
/// Contract: fields stay local; parsing/validation errors allow rescanning; logs omit credentials.
/// Visual: native form with an Android instruction, Scan QR and red inline errors only.
/// Verification: QRTextEngineTests covers parsed-field invocation; camera/layout needs iOS testing.
struct ParentHomeView: View {
    let onConnect: (Invocation) -> Void
    private let showsManualControls = false // Retain the six boxes and Connect without rendering them.
    @State private var ssid = ""
    @State private var pass = ""
    @State private var host = ""
    @State private var port = ""
    @State private var code = ""
    @State private var mode = ""
    @State private var validationMessage: String?
    @State private var showsQRScanner = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("On Android, tap \"Show QR code\", then scan it here.")
                    Button("Scan QR") {
                        validationMessage = nil
                        DiagLog.log("qr-scan started")
                        DiagLog.flush()
                        showsQRScanner = true
                    }.accessibilityIdentifier("scanQR")
                }
                if showsManualControls {
                    Section("Android connection") {
                        TextField("SSID", text: $ssid).accessibilityIdentifier("manualSSID")
                        SecureField("Password", text: $pass).accessibilityIdentifier("manualPassword")
                        TextField("Host", text: $host).keyboardType(.decimalPad).accessibilityIdentifier("manualHost")
                        TextField("Port", text: $port).keyboardType(.numberPad).accessibilityIdentifier("manualPort")
                        TextField("Code", text: $code).keyboardType(.numberPad).accessibilityIdentifier("manualCode")
                        TextField("Mode (recv or send)", text: $mode).accessibilityIdentifier("manualMode")
                    }
                    Section {
                        Button("Connect", action: connect).accessibilityIdentifier("manualConnect")
                    }
                }
                if let validationMessage {
                    Section {
                        Text(validationMessage).foregroundColor(.red)
                            .accessibilityIdentifier("manualConnectError")
                    }
                }
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .navigationTitle("ClipDrop")
            .sheet(isPresented: $showsQRScanner) {
                QRScanView(onScan: fillFromQR, onError: { message in
                    showsQRScanner = false
                    validationMessage = message
                })
            }
        }
    }

    /// Purpose: populate all six hidden boxes from one decoded QR, then automatically Connect.
    /// Invocation: QRScanView's single-result callback on the main queue.
    /// Contract: parse before changing any field; invoke the same connect() as the retained button
    /// only after all assignments. Errors remain visible for rescanning; logs omit payloads.
    /// Verification: QRTextEngineTests covers parsed-field validation; camera-to-route needs iOS.
    private func fillFromQR(_ text: String) {
        showsQRScanner = false
        do {
            let fields = try QRTextEngine.parse(text)
            ssid = fields.ssid
            pass = fields.password
            host = fields.host
            port = fields.port
            code = fields.code
            mode = fields.mode
            validationMessage = nil
            DiagLog.log("qr-scan parsed ok")
            DiagLog.log("qr-scan auto-connect")
            connect()
        } catch {
            validationMessage = error.localizedDescription
            DiagLog.log("qr-scan parse error")
        }
        DiagLog.flush()
    }

    /// Purpose: report typed validation separately from actual connection results.
    /// Invocation: successful Scan QR or the retained hidden Connect button.
    /// Contract: both entry points use Fields.invocation -> Invocation.typed -> onConnect;
    /// credentials never enter logs; the existing
    /// coordinators log network/transfer outcomes. Verification: validation unit tests + source review.
    private func connect() {
        DiagLog.log("typed-connect attempt")
        do {
            let inv = try QRTextEngine.Fields(ssid: ssid, password: pass, host: host,
                                              port: port, code: code, mode: mode).invocation()
            validationMessage = nil
            DiagLog.log("typed-connect validated; routing mode=\(inv.mode.rawValue)")
            DiagLog.flush()
            onConnect(inv)
        } catch {
            validationMessage = error.localizedDescription
            DiagLog.log("typed-connect rejected: \(error.localizedDescription)")
            DiagLog.flush()
        }
    }
}
