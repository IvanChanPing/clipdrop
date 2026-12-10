// ScreenshotTests.swift — ClipDrop UI snapshots (docs/PLAN_NFC_RECEIVE_STEPS step 6 · fable next-steps)
//
// WHAT: renders each O+ screen off-screen with ImageRenderer (iOS 16+) and attaches the PNG as an
// XCTAttachment(.keepAlways) so CI's `xcodebuild test -resultBundlePath` records them; the CI job then
// extracts them with `xcparse screenshots` and uploads them as an artifact. WHY: there is no Mac here, so
// this is the ONLY way to actually SEE the blind-written O+ UI render and check fidelity vs the decompile.
// Render failures fail the test, so missing images cannot pass the UI-preservation gate. Attachments
// still require baseline comparison and actual flow/motion review. STATUS: runs on the CI simulator.
import XCTest
import SwiftUI
import UIKit
@testable import ClipDrop

@MainActor
final class ScreenshotTests: XCTestCase {
    /// Purpose: renders the unchanged fixed-size screen and fails if a comparison image is unavailable.
    /// Invocation: testCaptureScreens; existing geometry, scale and appearance fixtures stay unchanged.
    /// Contract: every requested screen yields a retained image or an XCTest failure, never a silent skip.
    /// Verification: execute through ClipDropTests on the authorized Mac simulator route.
    private func shot<V: View>(_ name: String, _ view: V, dark: Bool = false) {
        let host = view
            .frame(width: 393, height: 852)
            .environment(\.colorScheme, dark ? .dark : .light)
        let renderer = ImageRenderer(content: host)
        renderer.scale = 3
        guard let image = renderer.uiImage else { XCTFail("screenshot render failed: \(name)"); return }
        let att = XCTAttachment(image: image)
        att.name = name
        att.lifetime = .keepAlways
        add(att)
    }

    func testCaptureScreens() {
        // 00 clip chooser — send-only button (the App Clip entry after Open)
        let clipInv = Invocation(url: URL(string: "https://x/s?ssid=N&pass=p&host=h&port=1&code=c&name=Pixel")!)!
        shot("00-clip-home-light", ClipHomeView(invocation: clipInv))
        shot("00b-clip-home-dark", ClipHomeView(invocation: clipInv), dark: true)
        let clipRing = OShareDeviceTileState(id: "a", name: "iPhone 15 Pro",
                                             glyphAsset: "icon_mobile", transfer: .receiving(percent: 68))
        let clipSendPanel = OSharePanelViewState(title: OShareStrings.fileTransfer,
                                                 localDeviceName: "iPhone", localDeviceModel: "iPhone 15 Pro",
                                                 panel: .deviceList(my: [clipRing], other: []))
        shot("00c-clip-sending-light",
             ClipSendingView(state: OShareSendScreenState(panel: clipSendPanel, pickedCount: 1, phase: .transferring)))
        shot("00d-clip-sending-done-light",
             ClipSendingView(state: OShareSendScreenState(panel: clipSendPanel, pickedCount: 1, phase: .done)))
        // O+ send-flow screens rebuilt from the real app's screenshots (2026-08-05).
        shot("00e-clip-radar-picker-light",
             OShareRadarPicker(localName: "iPhone 15 Pro", peers: [
                RadarPeer(id: "1", name: "OnePlus 13", short: "1+", tint: OShareColor.radarPeerAlt),
                RadarPeer(id: "2", name: "OPPO Find X8 Pro", short: "oppo"),
             ]))
        shot("00f-clip-waiting-accept-light",
             OSharePeerLinkView(phase: .waitingAccept, localName: "iPhone 15 pro",
                                peerName: "OPPO Find X8 Pro"))
        shot("00g-clip-connecting-light",
             OSharePeerLinkView(phase: .connecting, localName: "iPhone 15 pro",
                                peerName: "OPPO Find X8 Pro"))

        // 01/02 manual-connect form, light + dark; rendering never starts a connection.
        shot("01-home-light", ParentHomeView(onConnect: { _ in }, validationMessage: .constant(nil)))
        shot("02-home-dark", ParentHomeView(onConnect: { _ in }, validationMessage: .constant(nil)), dark: true)

        // 03/04 send — panel with the receiver tile
        let receiver = OShareDeviceTileState(id: "a", name: "Pixel 8", glyphAsset: "icon_mobile",
                                             transfer: .receiving(percent: 42))
        let sendPanel = OSharePanelViewState(title: OShareStrings.sendToIPhone,
                                             localDeviceName: "Mike's iPhone", localDeviceModel: "iPhone 15 Pro",
                                             panel: .deviceList(my: [receiver], other: []))
        shot("03-send-ready-light",
             OShareSendScreen(state: .init(panel: sendPanel, pickedCount: 3, phase: .ready)))
        shot("04-send-transferring-dark",
             OShareSendScreen(state: .init(panel: sendPanel, pickedCount: 3, phase: .transferring,
                                           waitingForSecondTap: true)), dark: true)

        // 05/06 receive — the COUI accept dialog (thumbnail + message + Decline/Accept)
        let sender = OShareDeviceTileState(id: "s", name: "Pixel 8", glyphAsset: "icon_mobile")
        let recvPanel = OSharePanelViewState(title: OShareStrings.iosAppName,
                                             localDeviceName: "Mike's iPhone", localDeviceModel: "iPhone 15 Pro",
                                             panel: .deviceList(my: [], other: [sender]))
        let offer = OShareReceiveScreenState.Offer(sender: "Ivan", firstFile: "IMG_0001.jpg",
                                                   count: 3, totalBytes: 12_345_678, kind: .photos)
        shot("05-receive-offer-light", OShareReceiveScreen(state: .init(panel: recvPanel, offer: offer)))
        shot("06-receive-offer-dark", OShareReceiveScreen(state: .init(panel: recvPanel, offer: offer)), dark: true)

        // 07 install-offer card
        shot("07-install-card-light", OShareInstallOfferCard().padding())

        // 08–12 approved iOS design (docs/design/ios-flows): send ring at 42% with 3 picks, receive
        // receiving + complete banners, full-app connected screen (Files | Photos).
        let sendPanel42 = OSharePanelViewState(title: OShareStrings.panelTitle,
                                               localDeviceName: "iPhone", localDeviceModel: "iPhone",
                                               panel: .deviceList(my: [receiver], other: []))
        shot("08-ios-sending-42",
             ClipSendingView(state: OShareSendScreenState(panel: sendPanel42, pickedCount: 3, phase: .transferring),
                             peerName: "Pixel 8"))
        let recvTile42 = OShareDeviceTileState(id: "s", name: "Pixel 8", glyphAsset: "icon_mobile",
                                               transfer: .receiving(percent: 42))
        let recvPanel42 = OSharePanelViewState(title: OShareStrings.panelTitle,
                                               localDeviceName: "iPhone", localDeviceModel: "iPhone",
                                               panel: .deviceList(my: [], other: [recvTile42]))
        shot("09-ios-receiving-42",
             OShareReceiveScreen(state: .init(panel: recvPanel42, transfer: .receiving(percent: 42),
                                               fileCount: 3, totalBytes: 12_345_678)))
        shot("10-ios-receive-complete",
             OShareReceiveScreen(state: .init(panel: recvPanel42, transfer: .done, fileCount: 3, totalBytes: 12_345_678),
                                 onOpen: {}))
        let appInv = Invocation(url: URL(string: "https://x/s?ssid=N&pass=p&host=h&port=1&code=c&name=Pixel%208")!)!
        shot("11-ios-app-connected",
             ClipHomeView(invocation: appInv, autoOpenPicker: false, offersInstall: false, showFilesButton: true))
        shot("12-ios-receive-offer-dark", OShareReceiveScreen(state: .init(panel: recvPanel, offer: offer)), dark: true)
        // 13–15 clip saving flow (2026-12-09): Save to Files + Get the full app, then the after-save guide
        // (confirmed save / unconfirmed save) with Open Files.
        shot("13-clip-receive-save",
             OShareReceiveScreen(state: .init(panel: recvPanel42, transfer: .done, fileCount: 3, totalBytes: 12_345_678),
                                 onSave: {}, onGetApp: {}))
        shot("14-clip-receive-saved",
             OShareReceiveScreen(state: .init(panel: recvPanel42, transfer: .done, fileCount: 3, totalBytes: 12_345_678),
                                 onSave: {}, saved: true, onGetApp: {}, onOpenFiles: {}, guideOpensFolder: true))
        shot("15-clip-receive-save-hint",
             OShareReceiveScreen(state: .init(panel: recvPanel42, transfer: .done, fileCount: 3, totalBytes: 12_345_678),
                                 onSave: {}, saveHint: true, onGetApp: {}, onOpenFiles: {}))
    }
}
