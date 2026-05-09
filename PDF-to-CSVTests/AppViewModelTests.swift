import Testing
import Foundation
@testable import PDF_to_CSV

@Suite("AppViewModel")
@MainActor
struct AppViewModelTests {
    @Test("deduplicates transactions with identical fingerprints across files")
    func deduplication() {
        let t1 = Transaction(id: UUID(), date: "01/04/2026", description: "A",
                             debit: "100.00", credit: "", balance: "900.00")
        let t2 = Transaction(id: UUID(), date: "01/04/2026", description: "A",
                             debit: "100.00", credit: "", balance: "900.00") // same fingerprint as t1
        let t3 = Transaction(id: UUID(), date: "02/04/2026", description: "B",
                             debit: "200.00", credit: "", balance: "700.00")

        let vm = AppViewModel()
        let file1 = LoadedFile(id: UUID(), url: URL(fileURLWithPath: "/tmp/a.pdf"),
                               filename: "a.pdf", pageCount: 1, transactions: [t1, t3])
        let file2 = LoadedFile(id: UUID(), url: URL(fileURLWithPath: "/tmp/b.pdf"),
                               filename: "b.pdf", pageCount: 1, transactions: [t2, t3])

        vm.mergeFiles([file1, file2])

        #expect(vm.transactions.count == 2)
    }

    @Test("preserves order after deduplication")
    func orderPreserved() {
        let t1 = Transaction(id: UUID(), date: "01/04/2026", description: "A",
                             debit: "100.00", credit: "", balance: "900.00")
        let t2 = Transaction(id: UUID(), date: "02/04/2026", description: "B",
                             debit: "200.00", credit: "", balance: "700.00")

        let vm = AppViewModel()
        let file = LoadedFile(id: UUID(), url: URL(fileURLWithPath: "/tmp/a.pdf"),
                              filename: "a.pdf", pageCount: 1, transactions: [t1, t2])
        vm.mergeFiles([file])

        #expect(vm.transactions[0].date == "01/04/2026")
        #expect(vm.transactions[1].date == "02/04/2026")
    }
}
