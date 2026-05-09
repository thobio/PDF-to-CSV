import Foundation
import Testing
@testable import PDF_to_CSV

@Suite("Transaction")
struct TransactionTests {
    @Test("fingerprint is date|amount|balance for debit")
    func fingerprintDebit() {
        let t = Transaction(id: UUID(), date: "01/04/2026", description: "Test",
                            debit: "824.82", credit: "", balance: "24661.68")
        #expect(t.fingerprint == "01/04/2026|824.82|24661.68")
    }

    @Test("fingerprint uses credit amount when debit is empty")
    func fingerprintCredit() {
        let t = Transaction(id: UUID(), date: "02/04/2026", description: "Deposit",
                            debit: "", credit: "5000.00", balance: "29661.68")
        #expect(t.fingerprint == "02/04/2026|5000.00|29661.68")
    }
}
