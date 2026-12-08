// ClipSendingView.swift — ClipDrop SharedUI (send-progress screen · user steer 2026-08-04)
//
// WHAT: the SEND progress screen, grounded in the REAL O+ Connect iOS web UI screenshots the user
// supplied (connect.oppo.com "File transfer" / "Receive files"): a large centred circular progress
// ring with a big "68 %" in the middle, a bold status line ("Sending…") + a grey count subtitle, and a
// single pill button at the bottom (white "Cancel" while sending). On success it becomes a blue
// outlined check + "Transfer completed" + a Done / Install-offer action; on failure a "Try again" pill.
// WHY: replaces the invented device-panel send screen for the clip with the user-requested ring look.
// SEAM: pure function of OShareSendScreenState (like OShareSendScreen) so it previews/screenshots from a
// static state; live updates come from ClipSendingHost, which observes the ClipSendCoordinator.
// STATUS: compile-only (macOS CI is the gate); on-device UNVERIFIED.
import SwiftUI

struct ClipSendingView: View {
    let state: OShareSendScreenState
    var onBack: () -> Void = {}
    var onCancel: () -> Void = {}
    var onRetry: () -> Void = {}
    var onClose: () -> Void = {}
    var offersInstall: Bool = true
    var onHowToInstall: () -> Void = {}
    /// "Keep sending" on the completed screen — back to the picker for another send (O+ has this link).
    var onKeepSending: () -> Void = {}
    /// Recipient shown on the O+ peer-link screens (waiting-to-accept / connecting).
    var peerName: String = ""
    var localName: String = "iPhone"

    // receiverTile — the single Android target tile; its OShareTransferState drives the ring + status.
    private var transfer: OShareTransferState {
        if case .deviceList(let my, _) = state.panel.panel, let t = my.first?.transfer { return t }
        return .idle
    }
    private var pct: Int { Int((transfer.ringProgress * 100).rounded()) }
    private func fileCount(_ verb: String) -> String {
        let n = max(state.pickedCount, 1)
        return "\(n) file\(n == 1 ? "" : "s") \(verb)"
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Spacer()
            // ring transforms into the check on completion — crossfade (tween, not a physics spec).
            ZStack {
                switch state.phase {
                // completed fades in only AFTER the ring has faded out (no 99/tick overlap).
                case .done:   completed.transition(.asymmetric(
                                  insertion: .opacity.animation(.easeInOut(duration: 0.25).delay(0.25)),
                                  removal: .opacity))
                case .failed: failed.transition(.opacity)
                default:
                    // O+ order: waiting-to-accept (consent) → connecting (hotspot) → progress ring.
                    if state.waitingForSecondTap {
                        OSharePeerLinkView(phase: .waitingAccept, localName: localName, peerName: peerName)
                            .transition(.opacity)
                    } else if transfer == .connecting || transfer == .pending {
                        OSharePeerLinkView(phase: .connecting, localName: localName, peerName: peerName)
                            .transition(.opacity)
                    } else {
                        progress.transition(.asymmetric(
                            insertion: .opacity,
                            removal: .opacity.animation(.easeInOut(duration: 0.25))))
                    }
                }
            }
            .animation(.easeInOut(duration: 0.35), value: state.phase)
            Spacer()
            bottom.padding(.horizontal, 24).padding(.bottom, 32)
        }
        .background(OShareColor.dialogSurface.ignoresSafeArea())
    }

    // navHeader — shared O+ send-flow bar: back chevron + centred "Send files" (matches the real app).
    private var header: some View { OShareSendHeader(onBack: onBack) }

    // progressRing — grey full-circle track + blue rounded-cap arc trimmed to progress, big "NN %"
    // centred; bold status line ("Sending…"/"Connecting…") + grey "N files in total" subtitle.
    private var progress: some View {
        VStack(spacing: 40) {
            ZStack {
                Circle().stroke(OShareColor.cardStroke, lineWidth: 12)
                Circle().trim(from: 0, to: transfer.ringProgress)
                    .stroke(OShareColor.primary, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.3), value: transfer.ringProgress)
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(pct)").font(.system(size: 60, weight: .semibold))
                    Text("%").font(.system(size: 22, weight: .semibold))
                        .foregroundColor(OShareColor.helpUsage)
                }
                .foregroundColor(OShareColor.shareAppText)
            }
            .frame(width: 220, height: 220)

            VStack(spacing: 6) {
                Text(transfer == .connecting ? OShareStrings.connecting : OShareStrings.sending)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundColor(OShareColor.shareAppText)
                // tapAgainHint (#3) — O+ "hold near the other device to send" while blocked on consent.
                if state.waitingForSecondTap {
                    Text(OShareStrings.clipTapAgainHint)
                        .font(OShareFont.panelSubtitle)
                        .foregroundColor(OShareColor.helpUsage)
                        .multilineTextAlignment(.center)
                } else {
                    Text(fileCount("in total"))
                        .font(OShareFont.panelSubtitle)
                        .foregroundColor(OShareColor.helpUsage)
                }
            }
        }
    }

    // failedState (#4) — neutral X/! ring + a headline reflecting WHY: "Canceled" vs "Disconnected"/reason.
    private var failed: some View {
        let canceled = transfer == .canceled
        return VStack(spacing: 40) {
            ZStack {
                Circle().stroke(OShareColor.helpUsage, lineWidth: 6).frame(width: 120, height: 120)
                Image(systemName: canceled ? "xmark" : "exclamationmark")
                    .font(.system(size: 54, weight: .semibold))
                    .foregroundColor(OShareColor.helpUsage)
            }
            Text(canceled ? OShareStrings.canceled
                          : (transfer.statusText.isEmpty ? OShareStrings.disconnected : transfer.statusText))
                .font(.system(size: 26, weight: .semibold))
                .foregroundColor(OShareColor.shareAppText)
        }
    }

    // completedState — blue outlined checkmark + "Transfer completed" + "N files sent".
    private var completed: some View {
        VStack(spacing: 40) {
            ZStack {
                Circle().stroke(OShareColor.primary, lineWidth: 6).frame(width: 120, height: 120)
                Image(systemName: "checkmark")
                    .font(.system(size: 54, weight: .semibold))
                    .foregroundColor(OShareColor.primary)
            }
            VStack(spacing: 6) {
                Text(OShareStrings.transferCompleted)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundColor(OShareColor.shareAppText)
                Text(fileCount("sent"))
                    .font(OShareFont.panelSubtitle)
                    .foregroundColor(OShareColor.helpUsage)
            }
        }
    }

    @ViewBuilder private var bottom: some View {
        switch state.phase {
        case .failed:
            if transfer == .canceled {
                // doneButton (#5) — a deliberate cancel returns to the chooser, not a retry.
                OShareButton(OShareStrings.done, fillWidth: true, action: onClose)
                    .accessibilityIdentifier("canceledDone")
            } else if state.needsNewTap {
                // tapAgainHint — grey one-line hint + "Done" (user steer 2026-12-08: "Done", not "Got it";
                // no Try again here because the Android already used this link's one-time code, so a
                // retry needs the phones tapped together again).
                VStack(spacing: 14) {
                    Text(OShareStrings.clipTapAgain)
                        .font(OShareFont.panelSubtitle)
                        .foregroundColor(OShareColor.helpUsage)
                        .multilineTextAlignment(.center)
                    OShareButton(OShareStrings.done, fillWidth: true, action: onClose)
                        .accessibilityIdentifier("tapAgainDone")
                }
            } else {
                // retryButton — blue capsule; re-runs the send.
                OShareButton(OShareStrings.clipTryAgain, fillWidth: true, action: onRetry)
            }
        case .done:
            // O+ completed screen: blue "Done" capsule + a "Keep sending" text link under it.
            VStack(spacing: 14) {
                OShareButton(OShareStrings.done, fillWidth: true, action: onClose)
                    .accessibilityIdentifier("sendDone")
                // keepSendingLink — only while this link can still be used; after a completed send the
                // Android's one-time code is spent, so sending more needs a new tap (Codex P1-7).
                if !state.needsNewTap {
                    Button(action: onKeepSending) {
                        Text(OShareStrings.keepSending)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(OShareColor.primary)
                    }
                    .buttonStyle(.plain)
                }
                if offersInstall && state.showInstallOffer {
                    OShareInstallOfferCard(onHowToInstall: onHowToInstall)
                }
            }
        default:
            // cancelPill — white rounded pill (O+ web "Cancel"); aborts the in-flight send.
            Button(action: onCancel) {
                Text(OShareStrings.receiveCancel)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(OShareColor.shareAppText)
                    .frame(maxWidth: .infinity).frame(height: 52)
                    .background(
                        Capsule().fill(OShareColor.dialogSurface)
                            .overlay(Capsule().stroke(OShareColor.cardStroke, lineWidth: 1))
                    )
            }
            .buttonStyle(.plain)
        }
    }
}

/// ClipSendingHost — observes the ClipSendCoordinator so the pure ClipSendingView re-renders as the
/// transfer progresses; presented full-screen by ClipHomeView after the user picks photos.
struct ClipSendingHost: View {
    @ObservedObject var coord: ClipSendCoordinator
    /// Opens the App Store for the full app — wires the install card's "How to install?" link, which
    /// was a no-op before (fable whole-flow review #7).
    @Environment(\.openURL) private var openURL
    /// Recipient name for the O+ peer-link screens (waiting-to-accept / connecting).
    var peerName: String = ""
    var onClose: () -> Void
    /// "Keep sending" — return to the recipient picker for another send (O+ completed screen).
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
                        peerName: peerName)
    }
}

struct ClipSendingView_Previews: PreviewProvider {
    static var previews: some View {
        let ring = OShareDeviceTileState(id: "a", name: "iPhone 15 Pro",
                                         glyphAsset: "icon_mobile", transfer: .receiving(percent: 68))
        let panel = OSharePanelViewState(title: OShareStrings.fileTransfer,
                                         localDeviceName: "iPhone", localDeviceModel: "iPhone 15 Pro",
                                         panel: .deviceList(my: [ring], other: []))
        return Group {
            ClipSendingView(state: .init(panel: panel, pickedCount: 1, phase: .transferring))
            ClipSendingView(state: .init(panel: panel, pickedCount: 1, phase: .done))
        }
    }
}
