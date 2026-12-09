// ClipSendingView.swift — ClipDrop SharedUI (send-progress screen · approved iOS design 2026-12-08)
//
// WHAT: the SEND screen after photos are picked, drawn to the approved mockups
// (docs/design/ios-flows 04-app-sending.png / 05-app-sent.png):
//   top:    frosted status pill "Connected to <Android>" (green dot)
//   middle: the picked photos as a row of thumbnails ABOVE the halo; the halo's blue ring fills with
//           the progress; bold title + grey detail line under it
//   bottom: white "Cancel" capsule with red text while sending; blue "Done" when finished
// STATES: connecting / waiting for the Android to accept → "Connecting to <name>" / "Waiting for <name>
//         to accept" (thumbnails dimmed, no ring); sending → ring + "Sending to <name>" + "42% · 3 photos";
//         done → green check + "Sent" + "3 photos sent to <name>"; failed → grey ✕/! + "Canceled" /
//         "Disconnected" and the existing Done / Try again rules.
// KEPT FOR TESTS: button labels "Cancel", "Done" (id sendDone / tapAgainDone / canceledDone), "Try again",
//         "Keep sending" — ClipSimTransferUITests matches these.
// SEAM: pure function of OShareSendScreenState + thumbnails; ClipSendingHost observes the coordinator.
// STATUS: compile-only until macOS CI; looks checked via ScreenshotTests + Simulator UI test screenshots.
import SwiftUI

struct ClipSendingView: View {
    let state: OShareSendScreenState
    var onBack: () -> Void = {}
    var onCancel: () -> Void = {}
    var onRetry: () -> Void = {}
    var onClose: () -> Void = {}
    var offersInstall: Bool = true
    var onHowToInstall: () -> Void = {}
    /// "Keep sending" on the completed screen — back to the picker for another send.
    var onKeepSending: () -> Void = {}
    /// The Android's name from the link (shown in the pill and titles).
    var peerName: String = ""
    var localName: String = "iPhone"
    /// Small thumbnails of the picked photos (first 3), loaded by the coordinator.
    var thumbnails: [UIImage] = []

    private var peer: String { peerName.isEmpty ? "Android" : peerName }

    // receiverTile — the single Android target tile; its OShareTransferState drives the ring + status.
    private var transfer: OShareTransferState {
        if case .deviceList(let my, _) = state.panel.panel, let t = my.first?.transfer { return t }
        return .idle
    }
    private var pct: Int { Int((transfer.ringProgress * 100).rounded()) }
    private var count: Int { max(state.pickedCount, 1) }
    private var isWaiting: Bool {
        state.phase != .done && state.phase != .failed &&
            (state.waitingForSecondTap || transfer == .connecting || transfer == .pending || transfer == .idle)
    }

    var body: some View {
        ZStack {
            FlowBackground()
            VStack(spacing: 0) {
                // statusPill — top centre, "Connected to Pixel 8".
                FlowStatusPill(text: "Connected to \(peer)").padding(.top, 12)
                Spacer()
                hero
                Spacer()
                bottom.padding(.horizontal, 20).padding(.bottom, 28)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: state.phase)
    }

    // hero — thumbnails row above the halo, then title + detail line.
    private var hero: some View {
        VStack(spacing: 0) {
            FlowThumbStrip(images: thumbnails, slots: min(count, 3), dimmed: isWaiting)
                .padding(.bottom, 30)
            FlowHalo(center: haloCenter, progress: haloProgress)
            Text(title)
                .font(.system(size: 26, weight: .bold))
                .multilineTextAlignment(.center)
                .padding(.top, 24)
            Text(detail)
                .font(.system(size: 16))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.top, 8)
        }
        .padding(.horizontal, 24)
    }

    private var haloCenter: FlowHaloCenter {
        switch state.phase {
        case .done: return .success
        case .failed: return .failed(transfer == .canceled ? "xmark" : "exclamationmark")
        default: return .phone
        }
    }

    private var haloProgress: Double? {
        if state.phase == .done || state.phase == .failed || isWaiting { return nil }
        return transfer.ringProgress
    }

    private var title: String {
        switch state.phase {
        case .done: return "Sent"
        case .failed:
            if transfer == .canceled { return OShareStrings.canceled }
            return transfer.statusText.isEmpty ? OShareStrings.disconnected : transfer.statusText
        default:
            if state.waitingForSecondTap { return "Waiting for \(peer) to accept" }
            if isWaiting { return "Connecting to \(peer)" }
            return "Sending to \(peer)"
        }
    }

    private var detail: String {
        switch state.phase {
        case .done: return "\(flowItemCount(count, state.pickedKind)) sent to \(peer)"
        case .failed: return state.needsNewTap ? "" : flowItemCount(count, state.pickedKind)
        default:
            if state.waitingForSecondTap { return OShareStrings.clipTapAgainHint }
            if isWaiting { return "Stay on this page." }
            return "\(pct)% · \(flowItemCount(count, state.pickedKind))"
        }
    }

    @ViewBuilder private var bottom: some View {
        switch state.phase {
        case .failed:
            if transfer == .canceled {
                // doneButton — a deliberate cancel returns to the start, not a retry.
                FlowCapsuleButton(title: OShareStrings.done, action: onClose)
                    .accessibilityIdentifier("canceledDone")
            } else if state.needsNewTap {
                // tapAgainHint — the Android already used this link's one-time code, so a retry needs a new tap.
                VStack(spacing: 14) {
                    Text(OShareStrings.clipTapAgain)
                        .font(.system(size: 15)).foregroundColor(.secondary).multilineTextAlignment(.center)
                    FlowCapsuleButton(title: OShareStrings.done, action: onClose)
                        .accessibilityIdentifier("tapAgainDone")
                }
            } else {
                // retryButton — blue capsule; re-runs the send.
                FlowCapsuleButton(title: OShareStrings.clipTryAgain, action: onRetry)
            }
        case .done:
            VStack(spacing: 14) {
                // doneButton — blue capsule, closes the send screen.
                FlowCapsuleButton(title: OShareStrings.done, action: onClose)
                    .accessibilityIdentifier("sendDone")
                // keepSendingLink — only while this link can still be used (one-time code not spent).
                if !state.needsNewTap {
                    Button(action: onKeepSending) {
                        Text(OShareStrings.keepSending).font(.system(size: 16, weight: .semibold)).foregroundColor(.blue)
                    }
                    .buttonStyle(.plain)
                }
                if offersInstall && state.showInstallOffer {
                    OShareInstallOfferCard(onHowToInstall: onHowToInstall)
                }
            }
        default:
            // cancelCapsule — white frosted capsule with red "Cancel"; aborts the in-flight send.
            FlowCapsuleButton(title: OShareStrings.receiveCancel, style: .destructive, action: onCancel)
        }
    }
}

/// ClipSendingHost — observes the ClipSendCoordinator so the pure ClipSendingView re-renders as the
/// transfer progresses; presented full-screen by ClipHomeView after the user picks photos.
struct ClipSendingHost: View {
    @ObservedObject var coord: ClipSendCoordinator
    /// Opens the App Store for the full app (install card's "How to install?" link).
    @Environment(\.openURL) private var openURL
    /// Recipient name for the titles and pill.
    var peerName: String = ""
    var onClose: () -> Void
    /// "Keep sending" — reopen the picker for another send.
    var onKeepSending: () -> Void = {}

    var body: some View {
        ClipSendingView(state: coord.state,
                        onBack: onClose,
                        onCancel: { coord.cancel() },
                        onRetry: { Task { await coord.startSending() } },
                        onClose: onClose,
                        offersInstall: coord.offersInstall,
                        onHowToInstall: { openURL(AppLinks.fullApp) },
                        onKeepSending: onKeepSending,
                        peerName: peerName,
                        thumbnails: coord.thumbnails)
    }
}

struct ClipSendingView_Previews: PreviewProvider {
    static var previews: some View {
        let ring = OShareDeviceTileState(id: "a", name: "Pixel 8",
                                         glyphAsset: "icon_mobile", transfer: .receiving(percent: 42))
        let panel = OSharePanelViewState(title: OShareStrings.fileTransfer,
                                         localDeviceName: "iPhone", localDeviceModel: "iPhone 15 Pro",
                                         panel: .deviceList(my: [ring], other: []))
        return Group {
            ClipSendingView(state: .init(panel: panel, pickedCount: 3, phase: .transferring), peerName: "Pixel 8")
            ClipSendingView(state: .init(panel: panel, pickedCount: 3, phase: .done), peerName: "Pixel 8")
        }
    }
}
