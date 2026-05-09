import Foundation
import PDFKit

enum PDFParser {
    enum ParseError: Error {
        case cannotOpenPDF
    }

    // Called from AppViewModel via Task.detached — must not be MainActor-isolated
    nonisolated static func parse(url: URL) throws -> (transactions: [Transaction], pageCount: Int) {
        guard let document = PDFDocument(url: url) else {
            throw ParseError.cannotOpenPDF
        }
        var fullText = ""
        for i in 0..<document.pageCount {
            fullText += (document.page(at: i)?.string ?? "") + "\n"
        }
        let transactions = try parse(text: fullText)
        return (transactions, document.pageCount)
    }

    // Testable entry point — works on raw text
    static func parse(text: String) throws -> [Transaction] {
        let lines = text.components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }

        let dateRegex = /^\d{2}\/\d{2}\/\d{4}/
        guard let firstIndex = lines.firstIndex(where: { $0.firstMatch(of: dateRegex) != nil }) else {
            return []
        }

        var blocks: [[String]] = []
        var current: [String] = []
        for line in lines[firstIndex...] {
            if line.firstMatch(of: dateRegex) != nil, !current.isEmpty {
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
        let dateRegex = /(\d{2}\/\d{2}\/\d{4})/
        guard let dateMatch = cleanedLines[0].firstMatch(of: dateRegex) else { return nil }
        let date = String(dateMatch.output.1)

        // Extract all decimal amounts, stripping Indian-format commas
        let amountRegex = /[\d,]+\.\d{2}/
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
        let amountsLineRegex = /^[\s\-\+\d\.,]+$/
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
