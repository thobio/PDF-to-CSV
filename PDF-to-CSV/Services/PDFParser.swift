import Foundation
import PDFKit

enum PDFParser {
    enum ParseError: Error {
        case cannotOpenPDF
    }

    // Called from AppViewModel via Task.detached — must not be MainActor-isolated
    nonisolated static func parse(url: URL) throws -> (transactions: [Transaction], pageCount: Int) {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        guard let document = PDFDocument(url: url) else {
            throw ParseError.cannotOpenPDF
        }
        let fullText = (0..<document.pageCount)
            .compactMap { document.page(at: $0)?.string }
            .joined(separator: "\n")
        let transactions = try parse(text: fullText)
        return (transactions, document.pageCount)
    }

    // Testable entry point — works on raw text
    nonisolated static func parse(text: String) throws -> [Transaction] {
        let lines = text.components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }

        guard let firstIndex = lines.firstIndex(where: { $0.firstMatch(of: dateLineRegex) != nil }) else {
            return []
        }

        var blocks: [[String]] = []
        var current: [String] = []
        for line in lines[firstIndex...] {
            if line.firstMatch(of: dateLineRegex) != nil, !current.isEmpty {
                blocks.append(current)
                current = []
            }
            current.append(line)
        }
        if !current.isEmpty { blocks.append(current) }

        return blocks.compactMap { parseBlock($0) }
    }

    private static let footerKeywords = [
        "Opening Balance", "Closing Balance", "Total Debit",
        "Total Credit", "GRAND TOTAL"
    ]

    private static let dateLineRegex    = /^\d{2}\/\d{2}\/\d{4}/
    private static let dateGroupRegex   = /(\d{2}\/\d{2}\/\d{4})/
    private static let amountRegex      = /[\d,]+\.\d{2}/
    private static let amountsLineRegex = /^[\s\-\+\d\.,]+$/

    private static func parseBlock(_ lines: [String]) -> Transaction? {
        guard !lines.isEmpty else { return nil }

        // Strip any footer lines that leaked into the block (e.g. last transaction
        // before the footer section has no date separator to stop at).
        let cleanedLines = lines.filter { line in
            !footerKeywords.contains(where: { line.contains($0) })
        }

        guard !cleanedLines.isEmpty else { return nil }

        let blockText = cleanedLines.joined(separator: " ")

        // If the first line isn't a date line, this is a footer-only block — skip.
        guard let dateMatch = cleanedLines[0].firstMatch(of: dateGroupRegex) else { return nil }
        let date = String(dateMatch.output.1)

        // Extract all decimal amounts, stripping Indian-format commas
        let amounts = blockText.matches(of: amountRegex)
            .map { String($0.output).replacingOccurrences(of: ",", with: "") }

        guard amounts.count >= 2 else { return nil }
        let balance  = amounts[amounts.count - 1]
        let txAmount = amounts[amounts.count - 2]

        let isCredit = blockText.contains("UPI/CR")  ||
                       blockText.contains("UPI/REV") ||
                       blockText.contains("UPI/REF") ||
                       (blockText.contains("DEP TFR") && !blockText.contains("UPI/DR"))

        // Build description: all lines after the date line, excluding any line
        // that consists solely of amounts, signs, and whitespace
        let rawDesc = Array(cleanedLines.dropFirst())
            .filter { $0.firstMatch(of: amountsLineRegex) == nil }
            .joined(separator: " ")

        let description = DescriptionCleaner.clean(rawDesc.isEmpty ? blockText : rawDesc)

        return Transaction(
            id: UUID(),
            date: date,
            description: description,
            debit: isCredit ? "" : txAmount,
            credit: isCredit ? txAmount : "",
            balance: balance
        )
    }
}
