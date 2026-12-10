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

/// Purpose: type or scan exactly the six labelled values Android shows beside its QR.
/// Invocation: icon launch; Scan QR fills the form; Connect validates before invoking onConnect.
/// Contract: fields stay local; diagnostics record attempt/rejection/routing without credentials.
/// Visual: native scrolling form, Scan QR, six labelled rows, blue Connect and red inline errors.
/// Verification: ManualInvocationTests covers validation; iPhone keyboard/layout needs UI testing.
struct ParentHomeView: View {
    let onConnect: (Invocation) -> Void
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
                    Text("On Android, turn on Receive from iPhone and tap Show QR code. Scan QR or type the values shown below the QR here.")
                    Button("Scan QR") {
                        validationMessage = nil
                        DiagLog.log("qr-scan started")
                        DiagLog.flush()
                        showsQRScanner = true
                    }.accessibilityIdentifier("scanQR")
                }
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
                    if let validationMessage {
                        Text(validationMessage).foregroundColor(.red)
                            .accessibilityIdentifier("manualConnectError")
                    }
                } footer: {
                    Text("Mode is from Android’s point of view: recv sends to Android; send receives from Android. Allow the Wi-Fi join and Local Network prompts when asked.")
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

    /// Purpose: populate all six visible boxes from one decoded QR without connecting.
    /// Invocation: QRScanView's single-result callback on the main queue.
    /// Contract: parse before changing any field; errors preserve typed values; logs omit payloads.
    /// Verification: QRTextEngineTests covers parsing; camera-to-form UI requires an iPhone.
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
        } catch {
            validationMessage = error.localizedDescription
            DiagLog.log("qr-scan parse error")
        }
        DiagLog.flush()
    }

    /// Purpose: report typed validation separately from actual connection results.
    /// Invocation: blue Connect button. Contract: credentials never enter logs; the existing
    /// coordinators log network/transfer outcomes. Verification: validation unit tests + source review.
    private func connect() {
        DiagLog.log("typed-connect attempt")
        do {
            let inv = try Invocation.typed(ssid: ssid, pass: pass, host: host, port: port, code: code, mode: mode)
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
