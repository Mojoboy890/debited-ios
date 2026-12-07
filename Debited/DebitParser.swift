import Foundation

struct ParsedDebit: Equatable {
    let amount: Double
    let merchant: String
    let date: Date
}

/// Same rules as the Android app's SampathSmsParser.
enum DebitParser {
    static let unknownMerchant = "Unknown Merchant"

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "dd/MM/yyyy HH:mm:ss"
        return formatter
    }()

    static func parse(_ message: String, received: Date) -> ParsedDebit? {
        let body = message
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let lowered = body.lowercased()
        guard lowered.contains("debited"), !lowered.contains("credited") else { return nil }

        guard
            let amountText = firstGroup(#"LKR\s*([\d,]+(?:\.\d{1,2})?)\s+debited"#, in: body),
            let amount = Double(amountText.replacingOccurrences(of: ",", with: ""))
        else { return nil }

        var date = received
        if let dateText = firstGroup(#"(\d{2}/\d{2}/\d{4}\s+\d{2}:\d{2}:\d{2})"#, in: body) {
            let parts = dateText.split(whereSeparator: { $0.isWhitespace })
            date = dateFormatter.date(from: parts.joined(separator: " ")) ?? received
        }
        return ParsedDebit(amount: amount, merchant: merchant(in: body), date: date)
    }

    private static func merchant(in body: String) -> String {
        var line = body.components(separatedBy: "\n").first ?? ""
        if let inquiry = line.range(of: "To Inq") {
            line = String(line[..<inquiry.lowerBound])
        }
        for marker in [" for ", " via "] {
            if let range = line.range(of: marker, options: .caseInsensitive) {
                let name = line[range.upperBound...].trimmingCharacters(in: .whitespaces)
                return name.isEmpty ? unknownMerchant : name
            }
        }
        return unknownMerchant
    }

    private static func firstGroup(_ pattern: String, in text: String) -> String? {
        guard
            let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
            let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
            let range = Range(match.range(at: 1), in: text)
        else { return nil }
        return String(text[range])
    }
}
