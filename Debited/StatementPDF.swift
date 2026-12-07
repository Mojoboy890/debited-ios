import UIKit

enum StatementPDF {
    static func make(_ ledger: MonthLedger) throws -> URL {
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let margin: CGFloat = 40
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("debited-\(ledger.month.fileName).pdf")

        let titleFont = UIFont.systemFont(ofSize: 18, weight: .bold)
        let headFont = UIFont.systemFont(ofSize: 10, weight: .bold)
        let bodyFont = UIFont.systemFont(ofSize: 10)
        let columns: [CGFloat] = [margin, margin + 75, margin + 120]
        let right = page.width - margin
        let debits = ledger.days.flatMap(\.debits).sorted { $0.date < $1.date }

        func draw(_ text: String, x: CGFloat, y: CGFloat, font: UIFont, width: CGFloat) {
            let style = NSMutableParagraphStyle()
            style.lineBreakMode = .byTruncatingTail
            (text as NSString).draw(
                in: CGRect(x: x, y: y, width: width, height: font.lineHeight + 2),
                withAttributes: [.font: font, .paragraphStyle: style, .foregroundColor: UIColor.black]
            )
        }
        func drawRight(_ text: String, y: CGFloat, font: UIFont) {
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.black]
            let size = (text as NSString).size(withAttributes: attributes)
            (text as NSString).draw(at: CGPoint(x: right - size.width, y: y), withAttributes: attributes)
        }
        func drawHeadings(y: CGFloat) {
            draw("Date", x: columns[0], y: y, font: headFont, width: 70)
            draw("Time", x: columns[1], y: y, font: headFont, width: 40)
            draw("Merchant", x: columns[2], y: y, font: headFont, width: 200)
            drawRight("Amount (LKR)", y: y, font: headFont)
        }

        try UIGraphicsPDFRenderer(bounds: page).writePDF(to: url) { context in
            context.beginPage()
            let wide = page.width - margin * 2
            draw("debited. Monthly Report", x: margin, y: margin, font: titleFont, width: wide)
            draw(ledger.month.title, x: margin, y: margin + 28, font: bodyFont, width: wide)
            draw(
                "\(ledger.count) transactions, total LKR \(Format.money(ledger.total))",
                x: margin, y: margin + 44, font: bodyFont, width: wide
            )
            var y = margin + 74
            drawHeadings(y: y)
            y += 20

            for debit in debits {
                if y > page.height - margin - 16 {
                    context.beginPage()
                    y = margin
                    drawHeadings(y: y)
                    y += 20
                }
                draw(Format.fullDate.string(from: debit.date), x: columns[0], y: y, font: bodyFont, width: 70)
                draw(Format.time.string(from: debit.date), x: columns[1], y: y, font: bodyFont, width: 40)
                draw(debit.merchant, x: columns[2], y: y, font: bodyFont, width: right - 110 - columns[2])
                drawRight(Format.money(debit.amount), y: y, font: bodyFont)
                y += 18
            }
        }
        return url
    }
}
