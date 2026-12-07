import SwiftUI
import UIKit

struct SettingsView: View {
    @Binding var theme: ThemeMode
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            List {
                Section("Theme") {
                    Picker("Theme", selection: $theme) {
                        ForEach(ThemeMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                Section {
                    ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text("\(index + 1)").font(.body.monospacedDigit()).foregroundColor(Ink.red)
                            Text(step)
                        }
                    }
                } header: {
                    Text("Connect bank messages")
                } footer: {
                    Text(footer)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private var steps: [String] {
        guard #available(iOS 16.0, *) else {
            return [
                "In Messages, hold a bank message and tap Copy.",
                "Here, tap + and paste it.",
                "Tap Save debit."
            ]
        }
        return [
            "Open the Shortcuts app and tap Automation, then +.",
            "Choose Message. Set Message Contains to: debited",
            "Add the action Log Bank SMS from debited.",
            "In its Message box, choose Shortcut Input, then save."
        ]
    }

    private var footer: String {
        if #available(iOS 17.0, *) {
            return "Choose Run Immediately to have debits stamped without asking."
        }
        if #available(iOS 16.0, *) {
            return "On iOS 16, your iPhone asks before each one. Tap Run on the notification when your bank texts you."
        }
        return "Logging from Shortcuts needs iOS 16 or newer."
    }
}

struct AddDebitView: View {
    @ObservedObject var store: DebitStore
    @Environment(\.dismiss) private var dismiss
    @State private var text: String
    @State private var problem: String?

    init(store: DebitStore, initialText: String) {
        self.store = store
        _text = State(initialValue: initialText)
    }

    var body: some View {
        NavigationView {
            Form {
                Section {
                    TextEditor(text: $text)
                        .frame(minHeight: 140)
                        .accessibilityLabel("Bank message")
                } header: {
                    Text("Paste the bank message")
                } footer: {
                    if let problem = problem {
                        Text(problem).foregroundColor(Ink.red)
                    }
                }
            }
            .navigationTitle("Add debit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save debit", action: save)
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private func save() {
        do {
            switch try store.log(text) {
            case .saved:
                dismiss()
            case .duplicate:
                problem = "This debit is already stamped."
            case .notADebit:
                problem = "No debit found. The message needs an amount like \"LKR 1,250.00 debited\"."
            }
        } catch {
            problem = error.localizedDescription
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
