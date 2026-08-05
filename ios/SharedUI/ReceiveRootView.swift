// ReceiveRootView.swift — ClipDrop Parent (docs/PLAN_NFC_RECEIVE_STEPS.md R2 wiring)
//
// WHAT: hosts a `ReceiveCoordinator` and renders the O+ `OShareReceiveScreen` from its state — the
// full-app RECEIVE screen (accept/decline COUI dialog → progress → done). WHY: R2's "wire OShareReceiveScreen"
// seam — the screen is a pure function of coord.state; the coordinator produces it. The real transport (R3)
// is gated on D-NFC1, so today the coordinator is fed a `FakeByteSource` (via `ReceiveCoordinator.demo()`);
// once R3 lands, only the source injected here changes. Routing `mode=send` invocations to this view is N2/R4.
// STATUS: compile-UNVERIFIED (no Mac).
import SwiftUI

struct ReceiveRootView: View {
    @StateObject private var coord: ReceiveCoordinator
    /// Dismiss the receive screen. Without this the clip's receive cover was a DEAD END — it had no
    /// back affordance at all, so the only exit was killing the clip (fable whole-flow review #1).
    private let onClose: () -> Void

    init(coordinator: ReceiveCoordinator, onClose: @escaping () -> Void = {}) {
        _coord = StateObject(wrappedValue: coordinator)
        self.onClose = onClose
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            screen
            // backChevron — plain dark "<" in a 44pt tap target, top-left; declines the offer (so the
            // sender is told, rather than left hanging) and closes the receive cover.
            Button(action: { coord.decline(); onClose() }) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(OShareColor.shareAppText)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.leading, 8)
        }
    }

    private var screen: some View {
        OShareReceiveScreen(state: coord.state,
                            onAccept: { Task { await coord.accept() } },
                            onDecline: { coord.decline() },
                            onRequestCancel: { coord.requestCancel() },
                            onConfirmCancel: { coord.confirmCancel() },
                            onDismissCancel: { coord.dismissCancel() })
    }
}

struct ReceiveRootView_Previews: PreviewProvider {
    static var previews: some View { ReceiveRootView(coordinator: .demo()) }
}
