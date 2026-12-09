package com.bridge.share.ui;

/**
 * UI-facing seam for the receive accept-prompt flow. The engine raises an
 * incoming transfer; the UI (bottom sheet OR overlay card) renders the
 * Accept/Decline prompt and reports the user's choice back. There is ALWAYS a
 * prompt — even for an NFC-initiated transfer (NFC only initiates; it never
 * auto-accepts).
 */
public interface ReceiveController {

    interface Ui {
        void onIncoming(IncomingTransfer transfer);
        void onProgress(int percent);
        void onComplete();
        void onCanceled();
    }

    void bind(Ui ui);
    void accept();
    void decline();
    void cancel();

    /**
     * Whether Accept must run through the invisible foreground-hop activity
     * ({@link TransferAcceptActivity}) that holds importance 100 so a real Wi-Fi-Direct
     * connect() survives. A REAL receive needs it; a DEMO/preview does not (there is no
     * peer to connect to), and launching it leaves a 30s invisible activity on screen with
     * nothing to dismiss it -> the screen "freezes" after the preview overlay disappears.
     */
    default boolean needsForegroundHop() { return true; }

    // ---- Optional wording + Open action for a non-Bridge caller (ClipDrop, 2026-12-09). Bridge's own
    // controllers keep these defaults, so its cards look and behave exactly as before. ----

    /** Card title; null keeps the presenter's own ("Bridge Share" sheet / "OnePlus Share" card). */
    default String appTitle() { return null; }

    /** Sender label for the floating card's progress line ("From iPhone"); null keeps its own. */
    default String peerName() { return null; }

    /** Accept/Decline row text on the floating card; null keeps its own. */
    default String incomingLine() { return null; }

    /** Complete-state text, e.g. "3 files received."; null keeps the presenter's own. */
    default String completeLine() { return null; }

    /** "Open"/"View" on the complete state. Default: Bridge Share's last received file. */
    default void openReceived(android.content.Context ctx) { ReceiveService.openReceived(ctx); }
}
