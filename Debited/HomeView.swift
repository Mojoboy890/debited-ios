import SwiftUI

enum ActiveSheet: Identifiable {
    case settings
    case add(String)
    case share(URL)

    var id: String {
        switch self {
        case .settings: return "settings"
        case .add: return "add"
        case .share: return "share"
        }
    }
}

struct HomeView: View {
    @ObservedObject var store: DebitStore

    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("theme") private var theme: ThemeMode = .system
    @AppStorage("welcomed") private var welcomed = false

    @State private var now = Date()
    @State private var month = Month(date: Date())
    @State private var openDebit: UUID?
    @State private var stampedMonth: Month?
    @State private var sheet: ActiveSheet?
    @State private var problem: String?
    @State private var pendingDelete: Debit?

    var body: some View {
        let ledger = MonthLedger(month: month, now: now, all: store.debits)
        VStack(spacing: 0) {
            header
            Rectangle().fill(Ink.rule).frame(height: 1)
            ScrollViewReader { scroller in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        StatementSlip(
                            ledger: ledger,
                            todayTotal: todayTotal,
                            allTimeTotal: MonthLedger.sum(store.debits),
                            alreadyStamped: stampedMonth == ledger.month,
                            onStamped: { stampedMonth = $0 },
                            onDayTapped: { day in
                                withAnimation { scroller.scrollTo("day-\(day)", anchor: .top) }
                            }
                        )
                        if !welcomed && store.debits.isEmpty { welcome }
                        monthStrip(ledger)
                        entries(ledger)
                    }
                    .padding(.bottom, 24)
                }
            }
        }
        .background(Ink.background.ignoresSafeArea())
        .onAppear { theme.apply() }
        .onChange(of: theme) { mode in mode.apply() }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                now = Date()
                try? store.loadIfNeeded()
            }
        }
        .onOpenURL { url in openLink(url) }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .settings: SettingsView(theme: $theme)
            case .add(let text): AddDebitView(store: store, initialText: text)
            case .share(let url): ShareSheet(url: url)
            }
        }
        .alert("Something went wrong", isPresented: isShowing($problem)) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(problem ?? "")
        }
        .alert("Delete this debit?", isPresented: isShowing($pendingDelete), presenting: pendingDelete) { debit in
            Button("Delete", role: .destructive) { delete(debit) }
            Button("Cancel", role: .cancel) {}
        } message: { debit in
            Text("LKR \(Format.money(debit.amount)), \(debit.merchant). This can't be undone.")
        }
    }

    private var todayTotal: Double {
        MonthLedger.sum(store.debits.filter { Month.calendar.isDate($0.date, inSameDayAs: now) })
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("debited.")
                    .font(.system(.largeTitle, design: .serif).weight(.bold))
                    .foregroundColor(Ink.text)
                Text("Every debit, stamped.")
                    .font(.footnote)
                    .foregroundColor(Ink.muted)
            }
            Spacer()
            Button { sheet = .add("") } label: {
                Image(systemName: "plus").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Add a bank SMS")
            Button { sheet = .settings } label: {
                Image(systemName: "gearshape").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Settings")
        }
        .foregroundColor(Ink.text)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Let's find out where it goes.")
                .font(.system(.title3, design: .serif).italic())
                .foregroundColor(Ink.text)
            Text("Connect your bank's messages once, and I'll stamp each new debit.")
                .font(.subheadline)
                .foregroundColor(Ink.muted)
            Button("Set up bank messages") {
                welcomed = true
                sheet = .settings
            }
            .buttonStyle(InkButtonStyle())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
    }

    private func monthStrip(_ ledger: MonthLedger) -> some View {
        let canGoForward = month < Month(date: now)
        return VStack(spacing: 10) {
            HStack {
                Button { month = month.previous } label: {
                    Image(systemName: "chevron.left").frame(width: 44, height: 44)
                }
                .accessibilityLabel("Previous month")
                Spacer()
                VStack(spacing: 2) {
                    Text(month.title).font(.headline)
                    Text(ledger.count == 1 ? "1 entry" : "\(ledger.count) entries")
                        .font(.caption)
                        .foregroundColor(Ink.muted)
                }
                Spacer()
                Button { month = month.next } label: {
                    Image(systemName: "chevron.right").frame(width: 44, height: 44)
                }
                .disabled(!canGoForward)
                .opacity(canGoForward ? 1 : 0.35)
                .accessibilityLabel("Next month")
            }
            .background(Ink.band)
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Ink.rule))

            Button("Print statement") { exportPDF(ledger) }
                .buttonStyle(InkButtonStyle())
                .disabled(ledger.count == 0)
                .opacity(ledger.count == 0 ? 0.5 : 1)
        }
        .foregroundColor(Ink.text)
        .padding(.horizontal, 16)
        .padding(.bottom, 14)
    }

    @ViewBuilder
    private func entries(_ ledger: MonthLedger) -> some View {
        if ledger.days.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Nothing debited in \(ledger.month.title).")
                    .font(.system(.title3, design: .serif).italic())
                    .foregroundColor(Ink.text)
                Text("The ink is dry. Tap + to add a bank message yourself.")
                    .font(.subheadline)
                    .foregroundColor(Ink.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        } else {
            ForEach(ledger.days) { day in
                DayHeader(day: day).id(day.id)
                ForEach(day.debits) { debit in
                    LedgerLine(
                        debit: debit,
                        isOpen: openDebit == debit.id,
                        onTap: { openDebit = openDebit == debit.id ? nil : debit.id },
                        onDelete: { pendingDelete = debit }
                    )
                }
            }
            HStack {
                Text("Total").foregroundColor(Ink.muted)
                Spacer()
                Text("LKR \(Format.money(ledger.total))")
                    .font(.system(.body, design: .monospaced).weight(.bold))
                    .foregroundColor(Ink.red)
            }
            .padding(16)
        }
    }

    private func isShowing<T>(_ value: Binding<T?>) -> Binding<Bool> {
        Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
    }

    private func delete(_ debit: Debit) {
        do {
            try store.delete(debit.id)
        } catch {
            problem = error.localizedDescription
        }
    }

    private func exportPDF(_ ledger: MonthLedger) {
        do {
            sheet = .share(try StatementPDF.make(ledger))
        } catch {
            problem = "Couldn't make the statement. Check that your iPhone has free space."
        }
    }

    /// debited://log?text=… fills in the form. Saving stays with you, because any website can open a link.
    private func openLink(_ url: URL) {
        guard
            url.scheme == "debited", url.host == "log",
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
            let text = items.first(where: { $0.name == "text" })?.value
        else { return }
        sheet = .add(text)
    }
}

struct InkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundColor(Ink.text)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(Ink.surface)
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Ink.text, lineWidth: 1.2))
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

struct DayHeader: View {
    let day: LedgerDay

    var body: some View {
        HStack {
            Text(day.label).font(.subheadline.weight(.semibold)).foregroundColor(Ink.text)
            Spacer()
            Text(Format.money(day.total))
                .font(.system(.footnote, design: .monospaced))
                .foregroundColor(Ink.muted)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Ink.band)
    }
}

struct LedgerLine: View {
    let debit: Debit
    let isOpen: Bool
    let onTap: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onTap) {
                HStack(spacing: 12) {
                    Text(Format.time.string(from: debit.date))
                        .font(.footnote.monospacedDigit())
                        .foregroundColor(Ink.muted)
                    Text(debit.merchant)
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(Ink.text)
                        .lineLimit(isOpen ? 3 : 1)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    Text(Format.money(debit.amount))
                        .font(.system(.subheadline, design: .monospaced).weight(.bold))
                        .foregroundColor(Ink.red)
                        .lineLimit(1)
                        .layoutPriority(1)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(isOpen ? "Hides the message" : "Shows the message")

            if isOpen {
                VStack(alignment: .leading, spacing: 10) {
                    Text(debit.rawBody).font(.footnote).foregroundColor(Ink.muted)
                    Button("Delete debit", role: .destructive, action: onDelete).font(.footnote)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
            }
            Rectangle().fill(Ink.rule).frame(height: 1)
        }
        .background(Ink.surface)
    }
}
