import Combine
import Foundation

struct Debit: Codable, Identifiable, Equatable {
    let id: UUID
    let amount: Double
    let merchant: String
    let date: Date
    let rawBody: String
}

enum LogResult: Equatable {
    case saved(Debit)
    case duplicate
    case notADebit
}

enum StoreError: LocalizedError {
    case unreadable

    var errorDescription: String? {
        "Couldn't open your saved debits. Unlock your iPhone and try again."
    }
}

/// Every debit, kept in one file on this iPhone. The app and its Shortcuts action share it.
@MainActor
final class DebitStore: ObservableObject {
    static let shared = DebitStore(fileURL: defaultFileURL())

    @Published private(set) var debits: [Debit] = []

    private let fileURL: URL
    private var isLoaded = false

    init(fileURL: URL) {
        self.fileURL = fileURL
        try? loadIfNeeded()
    }

    func log(_ message: String, received: Date = Date()) throws -> LogResult {
        try loadIfNeeded()
        guard let parsed = DebitParser.parse(message, received: received) else { return .notADebit }
        let body = message.trimmingCharacters(in: .whitespacesAndNewlines)

        // The same text at the same time is the same debit, shared twice.
        let isDuplicate = debits.contains {
            $0.rawBody == body && abs($0.date.timeIntervalSince(parsed.date)) < 60
        }
        if isDuplicate { return .duplicate }

        let debit = Debit(id: UUID(), amount: parsed.amount, merchant: parsed.merchant, date: parsed.date, rawBody: body)
        try save(debits + [debit])
        return .saved(debit)
    }

    func delete(_ id: UUID) throws {
        try loadIfNeeded()
        try save(debits.filter { $0.id != id })
    }

    /// Reading again once the phone is unlocked is safe; saving before a successful read is not.
    func loadIfNeeded() throws {
        if isLoaded { return }
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            isLoaded = true
            return
        }
        guard let data = try? Data(contentsOf: fileURL) else { throw StoreError.unreadable }
        if let saved = try? JSONDecoder().decode([Debit].self, from: data) {
            debits = saved
        } else {
            // Keep a damaged file instead of overwriting it.
            let name = "debits-damaged-\(Int(Date().timeIntervalSince1970)).json"
            let backup = fileURL.deletingLastPathComponent().appendingPathComponent(name)
            try FileManager.default.moveItem(at: fileURL, to: backup)
        }
        isLoaded = true
    }

    private func save(_ updated: [Debit]) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let data = try JSONEncoder().encode(updated)
        try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        debits = updated
    }

    private static func defaultFileURL() -> URL {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-demoData") { return DemoData.makeFile() }
        #endif
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return folder.appendingPathComponent("debits.json")
    }
}

#if DEBUG
/// Sample debits for screenshots. Never part of the app you install.
enum DemoData {
    static func makeFile() -> URL {
        let shops = ["Corner Grocery", "City Fuel", "Book Nook", "Corner Grocery", "Noodle Bar", "Pharmacy"]
        let start = Month(date: Date()).previous.start
        var debits: [Debit] = []
        var date = start.addingTimeInterval(9 * 3600)
        var index = 0
        while date < Date() {
            let shop = shops[index % shops.count]
            let amount = Double((index * 737) % 4900) + 250.5
            debits.append(Debit(id: UUID(), amount: amount, merchant: shop, date: date, rawBody: "LKR \(amount) debited for \(shop)"))
            date = date.addingTimeInterval(Double(13 + index % 9) * 3600)
            index += 1
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("demo-debits.json")
        try? JSONEncoder().encode(debits).write(to: url)
        return url
    }
}
#endif
