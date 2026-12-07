import SwiftUI
import UIKit

struct StatementSlip: View {
    let ledger: MonthLedger
    let todayTotal: Double
    let allTimeTotal: Double
    let alreadyStamped: Bool
    let onStamped: (Month) -> Void
    let onDayTapped: (Int) -> Void

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Ink.text).frame(height: 3)
            summary
            Rectangle().fill(Ink.rule).frame(height: 1).padding(.horizontal, 16)
            VStack(spacing: 6) {
                metric("Today", todayTotal)
                metric("All time", allTimeTotal)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            if ledger.count > 0 {
                TearLine()
                    .stroke(Ink.ruleStrong, style: StrokeStyle(lineWidth: 1, dash: [6, 6]))
                    .frame(height: 1)
                    .padding(.horizontal, 8)
                SpendBarcode(ledger: ledger, onDayTapped: onDayTapped).padding(16)
            }
        }
        .background(Ink.surface)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Ink.ruleStrong))
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(ledger.month.title).font(.footnote).foregroundColor(Ink.muted)
                Spacer()
                if ledger.count > 0 {
                    DebitedStamp(startsUp: !alreadyStamped, onStamped: { onStamped(ledger.month) })
                        .id(ledger.month)
                }
            }
            Text("LKR \(Format.money(ledger.total))")
                .font(.system(.title, design: .monospaced).weight(.bold))
                .foregroundColor(Ink.red)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            if let comparison = ledger.comparison {
                Text(comparison).font(.footnote).foregroundColor(Ink.muted)
            }
            if let note = ledger.note {
                Text(note)
                    .font(.system(.body, design: .serif).italic())
                    .foregroundColor(Ink.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
    }

    private func metric(_ label: String, _ amount: Double) -> some View {
        HStack {
            Text(label).font(.footnote).foregroundColor(Ink.muted)
            Spacer()
            Text("LKR \(Format.money(amount))")
                .font(.system(.footnote, design: .monospaced).weight(.semibold))
                .foregroundColor(Ink.text)
        }
    }
}

struct TearLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}

/// Comes down once per month viewed, with a thump.
struct DebitedStamp: View {
    let onStamped: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isUp: Bool

    init(startsUp: Bool, onStamped: @escaping () -> Void) {
        self.onStamped = onStamped
        _isUp = State(initialValue: startsUp)
    }

    var body: some View {
        Text("DEBITED")
            .font(.caption.weight(.black))
            .kerning(1.4)
            .foregroundColor(Ink.red)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .overlay(RoundedRectangle(cornerRadius: 2).stroke(Ink.red, lineWidth: 1.5))
            .rotationEffect(.degrees(-7))
            .scaleEffect(isUp && !reduceMotion ? 1.8 : 1)
            .opacity(isUp ? 0 : 1)
            .accessibilityHidden(true)
            .onAppear(perform: land)
    }

    private func land() {
        guard isUp else { return }
        onStamped()
        withAnimation(.easeIn(duration: 0.17).delay(0.15)) { isUp = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        }
    }
}

/// The receipt's barcode is the month: one bar per day, taller for more spent. Tap a day to jump to it.
struct SpendBarcode: View {
    let ledger: MonthLedger
    let onDayTapped: (Int) -> Void

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { proxy in
                let slot = proxy.size.width / CGFloat(max(ledger.bars.count, 1))
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(1...max(ledger.bars.count, 1), id: \.self) { day in
                        bar(day: day, slot: slot, height: proxy.size.height)
                    }
                }
            }
            .frame(height: 48)
            HStack {
                Text("1")
                Spacer()
                Text("\(ledger.bars.count)")
            }
            .font(.caption2)
            .foregroundColor(Ink.muted)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Spending for each day of \(ledger.month.title)")
    }

    private func bar(day: Int, slot: CGFloat, height: CGFloat) -> some View {
        let value = day <= ledger.bars.count ? CGFloat(ledger.bars[day - 1]) : 0
        let isSpent = value > 0
        let color = day == ledger.todayDay ? Ink.red : (isSpent ? Ink.text : Ink.rule)
        return Rectangle()
            .fill(color)
            .frame(
                width: slot * (isSpent ? 0.4 + 0.35 * value : 0.4),
                height: isSpent ? height * (0.18 + 0.82 * value) : 2
            )
            .frame(width: slot, height: height, alignment: .bottom)
            .contentShape(Rectangle())
            .onTapGesture {
                if isSpent { onDayTapped(day) }
            }
    }
}
