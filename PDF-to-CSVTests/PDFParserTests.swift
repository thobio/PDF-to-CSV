import Testing
import Foundation
@testable import PDF_to_CSV

@Suite("PDFParser")
struct PDFParserTests {
    private let sampleText = """
    State Bank of India
    Account Statement
    Account Number: XXXX1234
    Period: 01/04/2026 to 30/04/2026

    01/04/2026 01/04/2026
    WDL TFR
    UPI/DR/440007378970/JIO Post/YESB/paytm-5381/Paym
    0097692162094 AT 70230
    CHANGANASSERY- INDUSTRIAL ESTATE
    - 824.82 - 24,661.68
    02/04/2026 02/04/2026
    DEP TFR
    UPI/CR/550001234567/JANE DOE/HDFC/jane@upi/Ref
    + 5000.00 + 29,661.68
    03/04/2026 03/04/2026
    ATM WDL
    ATM CASH WITHDRAWAL AT CHANGANASSERY- INDUSTRIAL ESTATE
    - 2000.00 - 27,661.68
    Opening Balance: 25,486.50
    Closing Balance: 27,661.68
    Total Debit: 2,824.82
    Total Credit: 5,000.00
    """

    @Test("parses correct number of transactions, skipping header and footer")
    func transactionCount() throws {
        let transactions = try PDFParser.parse(text: sampleText)
        #expect(transactions.count == 3)
    }

    @Test("first transaction is debit with correct values")
    func firstTransactionDebit() throws {
        let transactions = try PDFParser.parse(text: sampleText)
        let t = try #require(transactions.first)
        #expect(t.date == "01/04/2026")
        #expect(t.debit == "824.82")
        #expect(t.credit == "")
        #expect(t.balance == "24661.68")
        #expect(t.description == "UPI/DR - JIO Post")
    }

    @Test("second transaction is credit with correct values")
    func secondTransactionCredit() throws {
        let transactions = try PDFParser.parse(text: sampleText)
        #expect(transactions[1].credit == "5000.00")
        #expect(transactions[1].debit == "")
        #expect(transactions[1].balance == "29661.68")
    }

    @Test("third transaction is ATM withdrawal")
    func thirdTransactionATM() throws {
        let transactions = try PDFParser.parse(text: sampleText)
        let t = transactions[2]
        #expect(t.debit == "2000.00")
        #expect(t.description == "ATM CASH - CHANGANASSERY- INDUSTRIAL ESTATE")
    }

    @Test("amounts with Indian comma formatting parsed correctly")
    func indianCommaFormatting() throws {
        let text = """
        01/04/2026 01/04/2026
        DEP TFR
        NEFT CREDIT
        + 1,00,000.00 + 1,24,661.68
        Opening Balance: 24,661.68
        """
        let transactions = try PDFParser.parse(text: text)
        #expect(transactions.first?.credit == "100000.00")
        #expect(transactions.first?.balance == "124661.68")
    }

    @Test("UPI refund classified as credit")
    func upiRefundIsCredit() throws {
        let text = """
        05/04/2026 05/04/2026
        WDL TFR
        UPI/REV/440007378970/Crunchyr/ICIC/crunch@upi/Ref
        + 499.00 + 25,160.68
        Opening Balance: 24,661.68
        """
        let transactions = try PDFParser.parse(text: text)
        let t = try #require(transactions.first)
        #expect(t.credit == "499.00")
        #expect(t.debit == "")
        #expect(t.description.contains("(Refund)"))
    }
}
