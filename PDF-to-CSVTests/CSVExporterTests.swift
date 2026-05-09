import Foundation
import Testing
@testable import PDF_to_CSV

@Suite("CSVExporter")
struct CSVExporterTests {
    private let sampleTransactions = [
        Transaction(id: UUID(), date: "01/04/2026", description: "UPI/DR - SWIGGY",
                    debit: "824.82", credit: "", balance: "24661.68"),
        Transaction(id: UUID(), date: "02/04/2026", description: "UPI/CR - JANE DOE",
                    debit: "", credit: "5000.00", balance: "29661.68"),
        Transaction(id: UUID(), date: "03/04/2026", description: "POS - BIG BAZAAR, KOCHI",
                    debit: "1200.00", credit: "", balance: "28461.68"),
    ]

    @Test("CSV header row is correct")
    func csvHeader() {
        let csv = CSVExporter.generateCSV(from: sampleTransactions)
        let lines = csv.components(separatedBy: "\n")
        #expect(lines[0] == "Date,Description,Debit,Credit,Balance")
    }

    @Test("CSV row count matches transaction count plus header")
    func csvRowCount() {
        let csv = CSVExporter.generateCSV(from: sampleTransactions)
        let lines = csv.components(separatedBy: "\n").filter { !$0.isEmpty }
        #expect(lines.count == 4)
    }

    @Test("Debit row formatted correctly")
    func debitRow() {
        let csv = CSVExporter.generateCSV(from: sampleTransactions)
        let lines = csv.components(separatedBy: "\n")
        #expect(lines[1] == "01/04/2026,UPI/DR - SWIGGY,824.82,,24661.68")
    }

    @Test("Credit row formatted correctly")
    func creditRow() {
        let csv = CSVExporter.generateCSV(from: sampleTransactions)
        let lines = csv.components(separatedBy: "\n")
        #expect(lines[2] == "02/04/2026,UPI/CR - JANE DOE,,5000.00,29661.68")
    }

    @Test("Description with comma is quoted")
    func descriptionWithCommaIsQuoted() {
        let csv = CSVExporter.generateCSV(from: sampleTransactions)
        let lines = csv.components(separatedBy: "\n")
        #expect(lines[3] == "03/04/2026,\"POS - BIG BAZAAR, KOCHI\",1200.00,,28461.68")
    }

    @Test("Default filename uses first and last dates")
    func defaultFilename() {
        let name = CSVExporter.defaultFilename(for: sampleTransactions)
        #expect(name == "transactions_01-04-2026_03-04-2026.csv")
    }

    @Test("Empty transactions produces header only")
    func emptyTransactions() {
        let csv = CSVExporter.generateCSV(from: [])
        #expect(csv == "Date,Description,Debit,Credit,Balance\n")
    }

    @Test("Description with embedded quote is RFC 4180 escaped")
    func descriptionWithEmbeddedQuote() {
        let t = Transaction(id: UUID(), date: "04/04/2026",
                            description: "5\" HDMI CABLE",
                            debit: "500.00", credit: "", balance: "27961.68")
        let csv = CSVExporter.generateCSV(from: [t])
        let lines = csv.components(separatedBy: "\n")
        #expect(lines[1] == "04/04/2026,\"5\"\" HDMI CABLE\",500.00,,27961.68")
    }
}
