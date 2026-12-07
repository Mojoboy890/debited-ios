import AppIntents

/// The action a Shortcuts automation runs when the bank texts you.
@available(iOS 16.0, *)
struct LogDebitIntent: AppIntent {
    static var title: LocalizedStringResource = "Log Bank SMS"
    static var description = IntentDescription("Records a bank debit message in debited.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Message")
    var message: String

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$message)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let text: String
        switch try DebitStore.shared.log(message) {
        case .saved(let debit):
            text = "Stamped: LKR \(Format.money(debit.amount)), \(debit.merchant)"
        case .duplicate:
            text = "Already stamped"
        case .notADebit:
            text = "Not a debit, so nothing was recorded"
        }
        return .result(dialog: IntentDialog(stringLiteral: text))
    }
}
