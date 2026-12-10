import Foundation

/// Purpose: turn Android's labelled QR text into the six manual connection box values.
/// Invocation: ParentHomeView after camera decoding; independently callable by unit tests.
/// Contract: pure parsing, no I/O/logging; first separator only, exact labels, credential bytes
/// preserved. Invocation.typed owns connection validation. Errors never echo scanned values.
/// Verification: QRTextEngineTests covers text framing, fields, credentials and invalid input.
enum QRTextEngine {
    struct Fields: Equatable {
        let ssid: String
        let password: String
        let host: String
        let port: String
        let code: String
        let mode: String

        /// Purpose: convert the six box values through the existing Connect validator.
        /// Invocation: parse validation, ParentHomeView.connect and pure scan-to-invocation tests.
        /// Contract: no I/O or routing; preserve credentials and propagate Invocation.typed errors.
        /// Verification: QRTextEngineTests covers both modes, preserved bytes and invalid values.
        func invocation() throws -> Invocation {
            try Invocation.typed(ssid: ssid, pass: password, host: host,
                                 port: port, code: code, mode: mode)
        }
    }

    enum ParseError: LocalizedError {
        case malformedLine, unknownLabel, duplicateLabel, missingField(String), badMode

        var errorDescription: String? {
            switch self {
            case .malformedLine: return "Each QR field must use Label: value on its own line."
            case .unknownLabel: return "The QR contains an unknown field label. Use the Android connection QR."
            case .duplicateLabel: return "The QR contains a repeated field label."
            case .missingField(let label): return "The QR is missing the \(label) field."
            case .badMode: return "The QR Mode must be recv or send."
            }
        }
    }

    static func parse(_ text: String) throws -> Fields {
        let labels = ["SSID", "Password", "Host", "Port", "Code", "Mode"]
        var values: [String: String] = [:]
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        for line in normalized.components(separatedBy: "\n") {
            if line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { continue }
            guard let separator = line.range(of: ": ") else { throw ParseError.malformedLine }
            let label = String(line[..<separator.lowerBound])
            guard labels.contains(label) else { throw ParseError.unknownLabel }
            guard values[label] == nil else { throw ParseError.duplicateLabel }
            values[label] = String(line[separator.upperBound...])
        }
        for label in labels {
            guard let value = values[label], !value.isEmpty else { throw ParseError.missingField(label) }
        }
        // All six keys are present after the loop; keep values as strings for the hidden boxes.
        let fields = Fields(ssid: values["SSID"]!, password: values["Password"]!,
                            host: values["Host"]!, port: values["Port"]!,
                            code: values["Code"]!, mode: values["Mode"]!)
        guard fields.mode == "recv" || fields.mode == "send" else { throw ParseError.badMode }
        _ = try fields.invocation()
        return fields
    }
}
