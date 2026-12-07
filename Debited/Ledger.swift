import Foundation

struct Month: Hashable, Comparable {
    let year: Int
    let month: Int

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        return calendar
    }

    init(year: Int, month: Int) {
        self.year = year
        self.month = month
    }

    init(date: Date) {
        let parts = Month.calendar.dateComponents([.year, .month], from: date)
        self.init(year: parts.year ?? 2000, month: parts.month ?? 1)
    }

    var next: Month { month == 12 ? Month(year: year + 1, month: 1) : Month(year: year, month: month + 1) }
    var previous: Month { month == 1 ? Month(year: year - 1, month: 12) : Month(year: year, month: month - 1) }

    var start: Date {
        Month.calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? Date(timeIntervalSince1970: 0)
    }

    var dayCount: Int { Month.calendar.range(of: .day, in: .month, for: start)?.count ?? 30 }
    var title: String { Format.monthTitle.string(from: start) }
    var name: String { Format.monthName.string(from: start) }
    var fileName: String { String(format: "%04d-%02d", year, month) }

    static func < (a: Month, b: Month) -> Bool { (a.year, a.month) < (b.year, b.month) }
}

enum Format {
    static let monthTitle = dates("MMMM yyyy")
    static let monthName = dates("MMMM")
    static let day = dates("EEE d MMM")
    static let time = dates("HH:mm")
    static let fullDate = dates("yyyy-MM-dd")

    private static let exact = numbers(decimals: 2)
    private static let round = numbers(decimals: 0)

    static func money(_ amount: Double) -> String { exact.string(from: NSNumber(value: amount)) ?? "0.00" }
    static func roundMoney(_ amount: Double) -> String { round.string(from: NSNumber(value: amount)) ?? "0" }

    private static func dates(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = format
        return formatter
    }

    private static func numbers(decimals: Int) -> NumberFormatter {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = true
        formatter.groupingSeparator = ","
        formatter.groupingSize = 3
        formatter.minimumFractionDigits = decimals
        formatter.maximumFractionDigits = decimals
        return formatter
    }
}

struct LedgerDay: Identifiable, Equatable {
    let day: Int
    let label: String
    let total: Double
    let debits: [Debit]
    var id: String { "day-\(day)" }
}

struct MonthLedger: Equatable {
    let month: Month
    let total: Double
    let count: Int
    let days: [LedgerDay]
    /// One value per day of the month, 0...1. Drawn as the barcode.
    let bars: [Double]
    let todayDay: Int?
    let note: String?
    let comparison: String?

    init(month: Month, now: Date, all: [Debit]) {
        let calendar = Month.calendar
        let debits = all
            .filter { $0.date >= month.start && $0.date < month.next.start }
            .sorted { $0.date > $1.date }
        let today = calendar.startOfDay(for: now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)
        let grouped = Dictionary(grouping: debits) { calendar.startOfDay(for: $0.date) }

        var days: [LedgerDay] = []
        for date in grouped.keys.sorted(by: >) {
            let list = grouped[date] ?? []
            let label: String
            if date == today {
                label = "Today"
            } else if date == yesterday {
                label = "Yesterday"
            } else {
                label = Format.day.string(from: date)
            }
            days.append(LedgerDay(
                day: calendar.component(.day, from: date),
                label: label,
                total: MonthLedger.sum(list),
                debits: list
            ))
        }

        // Square root keeps small days visible next to one huge day.
        let biggestDay = days.map(\.total).max() ?? 0
        var bars = [Double](repeating: 0, count: month.dayCount)
        for day in days where biggestDay > 0 && day.day <= bars.count {
            bars[day.day - 1] = (day.total / biggestDay).squareRoot()
        }

        let isCurrent = month == Month(date: now)
        let total = MonthLedger.sum(debits)

        // The running month is compared with the same number of days of the one before.
        let previous = month.previous
        var previousEnd = month.start
        if isCurrent {
            let daysIn = min(calendar.component(.day, from: now), previous.dayCount)
            previousEnd = calendar.date(byAdding: .day, value: daysIn, to: previous.start) ?? month.start
        }
        let previousTotal = MonthLedger.sum(all.filter { $0.date >= previous.start && $0.date < previousEnd })

        self.month = month
        self.total = total
        self.count = debits.count
        self.days = days
        self.bars = bars
        self.todayDay = isCurrent ? calendar.component(.day, from: now) : nil
        self.note = MonthLedger.clerkNote(debits: debits, days: days, total: total)
        self.comparison = MonthLedger.compare(month: month, isCurrent: isCurrent, total: total, previous: previousTotal)
    }

    static func sum(_ debits: [Debit]) -> Double { debits.reduce(0) { $0 + $1.amount } }

    /// The bank clerk's remark: always one true thing about this month, said a little drily.
    private static func clerkNote(debits: [Debit], days: [LedgerDay], total: Double) -> String? {
        if debits.isEmpty || total <= 0 { return nil }
        if debits.count == 1 { return "One debit. I barely opened the ink." }

        let named = debits.filter { $0.merchant != DebitParser.unknownMerchant }
        if debits.count >= 4, let biggest = named.max(by: { $0.amount < $1.amount }), biggest.amount / total >= 0.4 {
            let percent = Int((biggest.amount / total * 100).rounded())
            return "\(biggest.merchant) took \(percent)% of this in one go."
        }
        let afterMidnight = debits.filter { Month.calendar.component(.hour, from: $0.date) < 4 }.count
        if afterMidnight >= 3 { return "\(afterMidnight) debits after midnight. Get some sleep." }

        let visits = Dictionary(grouping: named, by: \.merchant).mapValues(\.count)
        let regular = visits.max { a, b in a.value == b.value ? a.key > b.key : a.value < b.value }
        if let regular = regular, regular.value >= 4 {
            return "\(regular.key), \(regular.value) times. They must know you by now."
        }
        guard let worst = days.max(by: { $0.total < $1.total }), let first = worst.debits.first else { return nil }
        return "\(Format.day.string(from: first.date)) hurt the most: LKR \(Format.roundMoney(worst.total))."
    }

    private static func compare(month: Month, isCurrent: Bool, total: Double, previous: Double) -> String? {
        if previous <= 0 || total <= 0 { return nil }
        let against = isCurrent ? "this time last month" : month.previous.name
        let difference = total - previous
        if abs(difference) < 1 { return "Same as \(against)" }
        return "LKR \(Format.roundMoney(abs(difference))) \(difference > 0 ? "more" : "less") than \(against)"
    }
}
