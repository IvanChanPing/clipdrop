// AppGroupStore.swift — ClipDrop SharedCore (docs/PLAN_NFC_RECEIVE_STEPS.md R1 · docs/APP_GROUP_HANDOFF.md)
//
// WHAT: the shared App-Group container contract for RECEIVE. When the iPhone receives files (mode=send),
// the app (or, in the App-Clip receive-preview, the clip) writes them into the group container
// `group.com.example.clipdrop` under `Inbox/<sessionID>/files/*` with an `Inbox/<sessionID>/manifest.json`
// so the full app can pick them up and save to Photos/Files (constraint 7 handoff, D-OQ4/D-OQ7).
// WHY a store type: keeps the layout + the PROTOCOL.md name-sanitizer + atomic (temp→rename) writes in ONE
// place so the clip and the full app — possibly different code versions — agree on the contract.
// HOW TESTED: unit-tested against a temp dir standing in for the container (the real container URL only
// resolves on device). Injectable `inboxRoot` makes that possible. STATUS: compile-UNVERIFIED (no Mac).
import Foundation

/// One received file's metadata (mirrors PROTOCOL.md v0 META minus the raw bytes; v0 has no integrity field).
struct ReceivedFileMeta: Codable, Equatable {
    var name: String       // final on-disk (sanitized, de-duped) name
    var mime: String
    var size: Int64
    var index: Int         // 0-based order within the session
}

/// The per-session manifest written alongside the files (the clip↔full-app handoff contract).
struct ReceiveManifest: Codable, Equatable {
    var sender: String
    var date: Date
    var files: [ReceivedFileMeta]
}

/// Streams one incoming file to a temp file and atomically renames it onto the final path only after all
/// `size` bytes arrive — a truncated/aborted transfer leaves NO file under the real name (PROTOCOL.md :63).
final class ReceiveFileWriter {
    private let tmpURL: URL
    private let handle: FileHandle
    private let filesDir: URL
    private(set) var written: Int64 = 0

    init(filesDir: URL) throws {
        self.filesDir = filesDir
        try FileManager.default.createDirectory(at: filesDir, withIntermediateDirectories: true)
        tmpURL = filesDir.appendingPathComponent(".tmp-\(UUID().uuidString)")
        FileManager.default.createFile(atPath: tmpURL.path, contents: nil)
        handle = try FileHandle(forWritingTo: tmpURL)
    }
    func append(_ data: Data) throws { try handle.write(contentsOf: data); written += Int64(data.count) }
    /// Atomic rename onto the sanitized final name; returns the name actually used (may be de-duped).
    func commit(suggestedName: String, existing: Set<String>) throws -> String {
        try? handle.close()
        let name = AppGroupStore.sanitize(suggestedName, existing: existing)
        let finalURL = filesDir.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: finalURL)
        try FileManager.default.moveItem(at: tmpURL, to: finalURL)
        return name
    }
    func discard() { try? handle.close(); try? FileManager.default.removeItem(at: tmpURL) }
}

struct AppGroupStore {
    static let appGroupID = "group.com.example.clipdrop"   // placeholder rewritten by ios/configure.sh
    /// `<container>/Inbox` — injectable so tests can point at a temp dir.
    let inboxRoot: URL
    init(inboxRoot: URL) { self.inboxRoot = inboxRoot }

    /// The real device container (nil if the entitlement/app-group isn't provisioned).
    static func container() -> AppGroupStore? {
        guard let c = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupID) else { return nil }
        return AppGroupStore(inboxRoot: c.appendingPathComponent("Inbox", isDirectory: true))
    }

    func sessionDir(_ id: String) -> URL { inboxRoot.appendingPathComponent(id, isDirectory: true) }
    func filesDir(_ id: String) -> URL { sessionDir(id).appendingPathComponent("files", isDirectory: true) }

    func createSession(_ id: String) throws {
        try FileManager.default.createDirectory(at: filesDir(id), withIntermediateDirectories: true)
    }
    func makeFileWriter(session: String) throws -> ReceiveFileWriter {
        try ReceiveFileWriter(filesDir: filesDir(session))
    }
    /// Names already committed in this session (for de-dupe).
    func existingNames(session: String) -> Set<String> {
        let items = (try? FileManager.default.contentsOfDirectory(atPath: filesDir(session).path)) ?? []
        return Set(items.filter { !$0.hasPrefix(".tmp-") })
    }
    func writeManifest(session: String, _ m: ReceiveManifest) throws {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try enc.encode(m)
        try FileManager.default.createDirectory(at: sessionDir(session), withIntermediateDirectories: true)
        let tmp = sessionDir(session).appendingPathComponent(".manifest.tmp")
        try data.write(to: tmp)
        let finalURL = sessionDir(session).appendingPathComponent("manifest.json")
        try? FileManager.default.removeItem(at: finalURL)
        try FileManager.default.moveItem(at: tmp, to: finalURL)
    }
    func readManifest(session: String) throws -> ReceiveManifest {
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        let url = sessionDir(session).appendingPathComponent("manifest.json")
        return try dec.decode(ReceiveManifest.self, from: Data(contentsOf: url))
    }

    // sanitize — PROTOCOL.md :52-56: strip control chars + backslash, take the basename, cap to 255 bytes,
    // replace empty/"."/".." with a generated name, de-dupe against existing (suffix stays within 255 bytes).
    static func sanitize(_ raw: String, existing: Set<String>) -> String {
        let cleaned = String(String.UnicodeScalarView(
            raw.unicodeScalars.filter { $0.value >= 0x20 && $0.value != 0x7f && $0 != "\\" }))
        var base = cleaned.split(separator: "/").last.map(String.init) ?? ""
        base = capBytes(base, 255)
        if base.isEmpty || base == "." || base == ".." { base = "file" }
        guard existing.contains(base) else { return base }
        let ns = base as NSString
        let ext = ns.pathExtension
        let stem = ns.deletingPathExtension
        let dotExt = ext.isEmpty ? "" : "." + ext
        var n = 1
        while true {
            let suffix = " (\(n))"
            let budget = max(0, 255 - suffix.utf8.count - dotExt.utf8.count)
            let candidate = capBytes(stem, budget) + suffix + dotExt
            if !existing.contains(candidate) { return candidate }
            n += 1
        }
    }
    /// Truncate to at most `maxBytes` UTF-8 bytes without splitting a character.
    static func capBytes(_ s: String, _ maxBytes: Int) -> String {
        if s.utf8.count <= maxBytes { return s }
        var out = ""; var count = 0
        for ch in s {
            let c = String(ch).utf8.count
            if count + c > maxBytes { break }
            out.append(ch); count += c
        }
        return out
    }
}
