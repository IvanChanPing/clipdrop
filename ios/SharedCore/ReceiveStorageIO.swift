import Foundation

/// Purpose: keeps receive commit/synchronization and manifest replacement off the UI executor.
/// Invocation: ReceiveCoordinator awaits one bounded file transaction at a time.
/// Contract: one serial utility queue; immutable snapshots cross the queue, never coordinator state.
/// Cancellation waits for a started commit to finish so a complete file is not discarded mid-publication.
/// Verification: ReceiveReliabilityTests checks the manifest writer's thread and failure propagation.
enum ReceiveStorageIO {
    private static let queue = DispatchQueue(label: "clipdrop.receive.storage", qos: .utility)

    static func perform<T>(_ operation: @escaping () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                do { continuation.resume(returning: try operation()) }
                catch { continuation.resume(throwing: error) }
            }
        }
    }
}
