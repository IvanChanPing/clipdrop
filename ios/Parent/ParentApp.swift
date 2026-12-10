import SwiftUI

/// Purpose: the full app connects from Scan QR or the installed-app NFC universal link.
/// Invocation: ParentHomeView Connect or NSUserActivityTypeBrowsingWeb on the WindowGroup content.
/// Contract: mode=recv uses the shared sender; mode=send uses the shared receiver and storage.
/// Invalid links return home to the existing red validation row; fixed logs omit URL credentials.
/// Visual: existing home, send and receive screens; no new controls or opening mechanism.
/// Verification: UniversalLinkTests and ManualInvocationTests cover parsing; no test run in this task.
@main
struct ParentApp: App {
    enum Route { case home, send(Invocation), receive(Invocation) }
    @State private var route: Route = .home
    @State private var validationMessage: String?

    var body: some Scene {
        WindowGroup {
            content
                .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                    DiagLog.log("universal-link opened")
                    defer { DiagLog.flush() }
                    guard let inv = Self.invocation(for: activity) else {
                        route = .home
                        validationMessage = "Check the connection fields and try again."
                        DiagLog.log("universal-link parse error")
                        return
                    }
                    validationMessage = nil
                    connect(inv)
                }
                .task { DiagLog.flush() }
        }
    }

    @ViewBuilder private var content: some View {
        switch route {
        case .home:             ParentHomeView(onConnect: connect, validationMessage: $validationMessage)
        // A typed connection enters the same send chooser as the previous parent URL route.
        case .send(let inv):    ClipHomeView(invocation: inv, autoOpenPicker: false, offersInstall: false,
                                             showFilesButton: true)
        case .receive(let inv): ReceiveRootView(coordinator: Self.makeReceiveCoordinator(inv))
        }
    }

    /// Purpose: parse the installed-app web activity with the existing shared URL parser.
    /// Invocation: browsing-web callback above; UniversalLinkTests supplies inert tag activities.
    /// Contract: missing URL or failed Invocation parsing returns nil without I/O or credential logs.
    /// Verification: unit test source compares both modes with the clip's strict entry result.
    static func invocation(for activity: NSUserActivity) -> Invocation? {
        guard let url = activity.webpageURL else { return nil }
        return Invocation(url: url)
    }

    /// Purpose: reuse the existing parent mode routing after QR validation or URL parsing.
    /// Invocation: home Connect callback or browsing-web activity. Contract: no network or new transfer path here;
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
/// The parent owns the validation binding so rejected web activities use the same error row.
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
    @Binding var validationMessage: String?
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
