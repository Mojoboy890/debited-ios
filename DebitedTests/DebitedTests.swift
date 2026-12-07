import XCTest
@testable import Debited

final class DebitedTests: XCTestCase {
    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 9) -> Date {
        Month.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func debit(_ amount: Double, _ merchant: String, _ when: Date) -> Debit {
        Debit(id: UUID(), amount: amount, merchant: merchant, date: when, rawBody: "")
    }

    private func temporaryFile() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
    }

    // MARK: Reading messages

    func testReadsAmountMerchantAndDate() throws {
        let sms = "LKR 1,250.50 debited from AC **1234 for CORNER SHOP To Inq Call 0110000000\r\n07/12/2026 14:05:33"
        let parsed = try XCTUnwrap(DebitParser.parse(sms, received: date(2020, 1, 1)))
        XCTAssertEqual(parsed.amount, 1250.5)
        XCTAssertEqual(parsed.merchant, "CORNER SHOP")
        let parts = Month.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: parsed.date)
        XCTAssertEqual([parts.year, parts.month, parts.day, parts.hour, parts.minute], [2026, 12, 7, 14, 5])
    }

    func testFallsBackToViaAndReceivedTime() {
        let received = date(2026, 12, 7)
        let parsed = DebitParser.parse("LKR 300 debited via ATM", received: received)
        XCTAssertEqual(parsed, ParsedDebit(amount: 300, merchant: "ATM", date: received))
    }

    func testIgnoresCreditsAndOtherMessages() {
        XCTAssertNil(DebitParser.parse("LKR 500.00 credited to your account", received: Date()))
        XCTAssertNil(DebitParser.parse("Your OTP is 1234", received: Date()))
        XCTAssertNil(DebitParser.parse("Your card was debited", received: Date()))
    }

    func testUnknownMerchant() {
        XCTAssertEqual(DebitParser.parse("LKR 10.00 debited", received: Date())?.merchant, "Unknown Merchant")
    }

    // MARK: Saving

    @MainActor
    func testSavesOnceAndSurvivesRestart() throws {
        let file = temporaryFile()
        let store = DebitStore(fileURL: file)
        let sms = "LKR 99.00 debited for TEA\n07/12/2026 14:05:33"
        guard case .saved = try store.log(sms) else { return XCTFail("Not saved") }
        XCTAssertEqual(try store.log(sms), .duplicate)
        XCTAssertEqual(try store.log("hello"), .notADebit)

        let reopened = DebitStore(fileURL: file)
        XCTAssertEqual(reopened.debits, store.debits)
        XCTAssertEqual(reopened.debits.count, 1)
        try reopened.delete(reopened.debits[0].id)
        XCTAssertTrue(DebitStore(fileURL: file).debits.isEmpty)
    }

    @MainActor
    func testKeepsADamagedFile() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("debits.json")
        try Data("not json".utf8).write(to: file)
        let store = DebitStore(fileURL: file)
        _ = try store.log("LKR 5.00 debited for GUM")
        XCTAssertEqual(store.debits.count, 1)
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        XCTAssertTrue(names.contains { $0.hasPrefix("debits-damaged-") })
    }

    // MARK: The month

    func testMonthArithmetic() {
        XCTAssertEqual(Month(year: 2026, month: 12).next, Month(year: 2027, month: 1))
        XCTAssertEqual(Month(year: 2026, month: 1).previous, Month(year: 2025, month: 12))
        XCTAssertEqual(Month(year: 2028, month: 2).dayCount, 29)
    }

    func testGroupsDaysAndComparesWithSamePointLastMonth() {
        let all = [
            debit(100, "A", date(2026, 12, 7)),
            debit(50, "B", date(2026, 12, 6)),
            debit(40, "C", date(2026, 11, 3)),
            debit(900, "D", date(2026, 11, 20))
        ]
        let ledger = MonthLedger(month: Month(year: 2026, month: 12), now: date(2026, 12, 7, 12), all: all)
        XCTAssertEqual(ledger.total, 150)
        XCTAssertEqual(ledger.days.map(\.label), ["Today", "Yesterday"])
        XCTAssertEqual(ledger.bars.count, 31)
        XCTAssertEqual(ledger.bars[6], 1)
        XCTAssertEqual(ledger.comparison, "LKR 110 more than this time last month")
    }

    func testClerkNotes() {
        let december = Month(year: 2026, month: 12)
        let now = date(2026, 12, 20)
        func note(_ debits: [Debit]) -> String? { MonthLedger(month: december, now: now, all: debits).note }
        XCTAssertNil(note([]))
        XCTAssertEqual(note([debit(5, "A", date(2026, 12, 1))]), "One debit. I barely opened the ink.")
        XCTAssertEqual(
            note((1...5).map { debit(100, "Tea Shop", date(2026, 12, $0)) }),
            "Tea Shop, 5 times. They must know you by now."
        )
        XCTAssertEqual(
            note((1...3).map { debit(100, "M\($0)", date(2026, 12, $0, 2)) }),
            "3 debits after midnight. Get some sleep."
        )
    }

    func testMakesAPDF() throws {
        let debits = (1...90).map { debit(Double($0), "Shop", date(2026, 12, $0 % 28 + 1)) }
        let ledger = MonthLedger(month: Month(year: 2026, month: 12), now: date(2026, 12, 30), all: debits)
        let data = try Data(contentsOf: StatementPDF.make(ledger))
        XCTAssertTrue(data.starts(with: Data("%PDF".utf8)))
    }
}
