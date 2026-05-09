import AppKit
import UniformTypeIdentifiers

enum CSVExporter {
    static func generateCSV(from transactions: [Transaction]) -> String {
        var lines = ["Date,Description,Debit,Credit,Balance"]
        for t in transactions {
            lines.append("\(t.date),\(escapeField(t.description)),\(t.debit),\(t.credit),\(t.balance)")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func escapeField(_ value: String) -> String {
        let needsQuoting = value.contains(",") || value.contains("\"")
                        || value.contains("\n") || value.contains("\r")
        guard needsQuoting else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    static func defaultFilename(for transactions: [Transaction]) -> String {
        let first = transactions.first?.date.replacingOccurrences(of: "/", with: "-") ?? "unknown"
        let last  = transactions.last?.date.replacingOccurrences(of: "/", with: "-") ?? "unknown"
        return "transactions_\(first)_\(last).csv"
    }

    /// Returns a success message, a failure error, or nil if the user cancelled.
    @MainActor
    static func export(_ transactions: [Transaction]) -> Result<String, Error>? {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = defaultFilename(for: transactions)
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        let csv = generateCSV(from: transactions)
        do {
            try csv.write(to: url, atomically: true, encoding: .utf8)
            return .success("Exported \(transactions.count) transactions")
        } catch {
            return .failure(error)
        }
    }
}
