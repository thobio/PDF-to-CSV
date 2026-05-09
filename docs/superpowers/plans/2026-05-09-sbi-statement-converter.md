# SBI Statement Converter Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a macOS SwiftUI app that parses SBI bank statement PDFs via PDFKit and exports a clean 5-column CSV file.

**Architecture:** `PDFParser` extracts raw text page-by-page, splits it into transaction blocks, and produces `[Transaction]` structs. `DescriptionCleaner` applies ordered payee-mapping rules. `AppViewModel` (@Observable, @MainActor) manages state and deduplicates across multiple PDFs. `DropZoneView` and `TransactionTableView` form the UI. `CSVExporter` writes via NSSavePanel.

**Tech Stack:** Swift 5.10, SwiftUI, AppKit (NSSavePanel), PDFKit, Swift Testing, xcodebuild, macOS 26.4+

---

## Important Project Facts

- `PDF-to-CSV.xcodeproj` uses `PBXFileSystemSynchronizedRootGroup` — **every `.swift` file placed anywhere inside `PDF-to-CSV/` is automatically compiled**. No pbxproj edits needed for source files.
- Swift module name is `PDF_to_CSV` (Xcode converts hyphens).
- `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` — all types are `@MainActor` by default unless explicitly `nonisolated` or a `Sendable` struct.
- Build command: `xcodebuild -project PDF-to-CSV.xcodeproj -scheme PDF-to-CSV -destination 'platform=macOS' build`
- Test command (after adding test target): `xcodebuild -project PDF-to-CSV.xcodeproj -scheme PDF-to-CSV -destination 'platform=macOS' test`

---

## File Map

| Action | Path | Purpose |
|--------|------|---------|
| Modify | `PDF-to-CSV.xcodeproj/project.pbxproj` | Display name + read-write sandbox |
| Replace | `PDF-to-CSV/ContentView.swift` | Root layout orchestrator |
| Replace | `PDF-to-CSV/PDF_to_CSVApp.swift` | Window scene config |
| Create | `PDF-to-CSV/AppViewModel.swift` | All app state, @Observable |
| Create | `PDF-to-CSV/Models/Transaction.swift` | Domain model |
| Create | `PDF-to-CSV/Models/LoadedFile.swift` | Per-file metadata |
| Create | `PDF-to-CSV/Services/DescriptionCleaner.swift` | Payee-mapping rules |
| Create | `PDF-to-CSV/Services/PDFParser.swift` | PDFKit extraction + block parsing |
| Create | `PDF-to-CSV/Services/CSVExporter.swift` | CSV formatting + NSSavePanel |
| Create | `PDF-to-CSV/Views/DropZoneView.swift` | Drag-drop + file picker |
| Create | `PDF-to-CSV/Views/TransactionTableView.swift` | Scrollable 5-column preview |
| Create | `PDF-to-CSV/Views/ToastView.swift` | Toast notification overlay |
| Create | `PDF-to-CSVTests/DescriptionCleanerTests.swift` | Unit tests for cleaning rules |
| Create | `PDF-to-CSVTests/CSVExporterTests.swift` | Unit tests for CSV output |
| Create | `PDF-to-CSVTests/PDFParserTests.swift` | Unit tests for block parsing |
| Create | `PDF-to-CSVTests/AppViewModelTests.swift` | Unit tests for deduplication |

---

## Task 1: Project Setup

**Files:**
- Modify: `PDF-to-CSV.xcodeproj/project.pbxproj`

- [ ] **Step 1: Set app display name and fix sandbox permissions**

In `project.pbxproj`, find the two `XCBuildConfiguration` blocks for the native target (IDs `C887ED512FAF71410052F8ED` and `C887ED522FAF71410052F8ED`). In both, add `INFOPLIST_KEY_CFBundleDisplayName` and change `ENABLE_USER_SELECTED_FILES`:

```
ENABLE_USER_SELECTED_FILES = "read-write";
INFOPLIST_KEY_CFBundleDisplayName = "SBI Statement Converter";
```

Replace both occurrences of:
```
ENABLE_USER_SELECTED_FILES = readonly;
```
with:
```
ENABLE_USER_SELECTED_FILES = "read-write";
INFOPLIST_KEY_CFBundleDisplayName = "SBI Statement Converter";
```

- [ ] **Step 2: Create source directories**

```bash
mkdir -p PDF-to-CSV/Models PDF-to-CSV/Services PDF-to-CSV/Views
```

- [ ] **Step 3: Add a Unit Test target in Xcode** *(one manual step)*

Open `PDF-to-CSV.xcodeproj` in Xcode. Choose File → New → Target → Unit Testing Bundle. Name it `PDF-to-CSVTests`. Ensure "Target to be Tested" is set to `PDF-to-CSV`. Close Xcode.

```bash
mkdir -p PDF-to-CSVTests
```

- [ ] **Step 4: Verify build passes**

```bash
xcodebuild -project PDF-to-CSV.xcodeproj -scheme PDF-to-CSV -destination 'platform=macOS' build 2>&1 | tail -5
```
Expected: `** BUILD SUCCEEDED **`

- [ ] **Step 5: Commit**

```bash
git add PDF-to-CSV.xcodeproj/project.pbxproj
git commit -m "chore: set display name and read-write sandbox for SBI Statement Converter"
```

---

## Task 2: Transaction and LoadedFile Models

**Files:**
- Create: `PDF-to-CSV/Models/Transaction.swift`
- Create: `PDF-to-CSV/Models/LoadedFile.swift`
- Create: `PDF-to-CSVTests/TransactionTests.swift`

- [ ] **Step 1: Write the failing test**

Create `PDF-to-CSVTests/TransactionTests.swift`:

```swift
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
```

- [ ] **Step 2: Run test to verify it fails**

```bash
xcodebuild -project PDF-to-CSV.xcodeproj -scheme PDF-to-CSV -destination 'platform=macOS' test -only-testing:PDF-to-CSVTests/TransactionTests 2>&1 | grep -E "FAILED|error:|BUILD"
```
Expected: build error — `Transaction` not defined.

- [ ] **Step 3: Create Transaction model**

Create `PDF-to-CSV/Models/Transaction.swift`:

```swift
import Foundation

struct Transaction: Identifiable, Hashable, Sendable {
    let id: UUID
    let date: String
    let description: String
    let debit: String
    let credit: String
    let balance: String

    var fingerprint: String {
        let amount = debit.isEmpty ? credit : debit
        return "\(date)|\(amount)|\(balance)"
    }
}
```

- [ ] **Step 4: Create LoadedFile model**

Create `PDF-to-CSV/Models/LoadedFile.swift`:

```swift
import Foundation

struct LoadedFile: Identifiable, Sendable {
    let id: UUID
    let url: URL
    let filename: String
    let pageCount: Int
    let transactions: [Transaction]
}
```

- [ ] **Step 5: Run test to verify it passes**

```bash
xcodebuild -project PDF-to-CSV.xcodeproj -scheme PDF-to-CSV -destination 'platform=macOS' test -only-testing:PDF-to-CSVTests/TransactionTests 2>&1 | tail -5
```
Expected: `** TEST SUCCEEDED **`

- [ ] **Step 6: Commit**

```bash
git add PDF-to-CSV/Models/ PDF-to-CSVTests/TransactionTests.swift
git commit -m "feat: add Transaction and LoadedFile models"
```

---

## Task 3: DescriptionCleaner

**Files:**
- Create: `PDF-to-CSV/Services/DescriptionCleaner.swift`
- Create: `PDF-to-CSVTests/DescriptionCleanerTests.swift`

- [ ] **Step 1: Write the failing tests**

Create `PDF-to-CSVTests/DescriptionCleanerTests.swift`:

```swift
import Testing
@testable import PDF_to_CSV

@Suite("DescriptionCleaner")
struct DescriptionCleanerTests {
    @Test("UPI/DR known payees", arguments: [
        ("UPI/DR/440007378970/SWIGGY I/ICIC/some@upi/Ref", "UPI/DR - SWIGGY Instamart"),
        ("UPI/DR/440007378970/SWIGGY/ICIC/some@upi/Ref",  "UPI/DR - SWIGGY"),
        ("UPI/DR/440007378970/Amazon P/ICIC/some@upi/Ref", "UPI/DR - Amazon Pay"),
        ("UPI/DR/440007378970/Amazon I/ICIC/some@upi/Ref", "UPI/DR - Amazon"),
        ("UPI/DR/440007378970/NETFLIX/ICIC/some@upi/Ref",  "UPI/DR - NETFLIX"),
        ("UPI/DR/440007378970/Flipkart/ICIC/some@upi/Ref", "UPI/DR - Flipkart"),
        ("UPI/DR/440007378970/Google I/ICIC/some@upi/Ref", "UPI/DR - Google Pay Credit"),
        ("UPI/DR/440007378970/JIO Post/YESB/some@upi/Ref", "UPI/DR - JIO Post"),
        ("UPI/DR/440007378970/APPLE ME/ICIC/some@upi/Ref", "UPI/DR - Apple Services"),
        ("UPI/DR/440007378970/Crunchyr/ICIC/some@upi/Ref", "UPI/DR - Crunchyroll"),
        ("UPI/DR/440007378970/BSNL Rec/ICIC/some@upi/Ref", "UPI/DR - BSNL Recharge"),
        ("UPI/DR/440007378970/ZEE ENTE/ICIC/some@upi/Ref", "UPI/DR - ZEE ENTERTAINMENT"),
        ("UPI/DR/440007378970/bookmysh/ICIC/some@upi/Ref", "UPI/DR - Bookmyshow"),
        ("UPI/DR/440007378970/BIGTREE/ICIC/some@upi/Ref",  "UPI/DR - Bookmyshow"),
        ("UPI/DR/440007378970/ZOMATO/ICIC/some@upi/Ref",   "UPI/DR - ZOMATO"),
        ("UPI/DR/440007378970/Airtel R/ICIC/some@upi/Ref", "UPI/DR - Airtel Recharge"),
        ("UPI/DR/440007378970/PhonePe/ICIC/some@upi/Ref",  "UPI/DR - PhonePe"),
        ("UPI/DR/440007378970/STAR HEA/ICIC/some@upi/Ref", "UPI/DR - STAR HEALTH"),
        ("UPI/DR/440007378970/JOHN DOE/HDFC/some@upi/Ref", "UPI/DR - JOHN DOE"),
    ])
    func upiDRKnownPayees(input: String, expected: String) {
        #expect(DescriptionCleaner.clean(input) == expected)
    }

    @Test("UPI/CR fallback")
    func upiCRFallback() {
        let input = "UPI/CR/440007378970/JANE DOE/HDFC/jane@upi/Ref"
        #expect(DescriptionCleaner.clean(input) == "UPI/CR - JANE DOE")
    }

    @Test("UPI/CR Remitly")
    func upiCRRemitly() {
        let input = "UPI/CR/440007378970/JOHN DOE/HDFC/remitly123@upi/Ref"
        #expect(DescriptionCleaner.clean(input) == "UPI/CR - JOHN DOE (Remitly)")
    }

    @Test("UPI/REV appends Refund")
    func upiREV() {
        let input = "UPI/REV/440007378970/Crunchyr/ICIC/some@upi/Ref"
        #expect(DescriptionCleaner.clean(input) == "UPI/DR - Crunchyroll (Refund)")
    }

    @Test("UPI/REF appends Refund")
    func upiREF() {
        let input = "UPI/REF/440007378970/JOHN DOE/HDFC/some@upi/Ref"
        #expect(DescriptionCleaner.clean(input) == "UPI/DR - JOHN DOE (Refund)")
    }

    @Test("ATM CASH extracts location")
    func atmCash() {
        let input = "ATM WDL ATM CASH WITHDRAWAL AT CHANGANASSERY- INDUSTRIAL ESTATE"
        #expect(DescriptionCleaner.clean(input) == "ATM CASH - CHANGANASSERY- INDUSTRIAL ESTATE")
    }

    @Test("POS OTHPG extracts merchant")
    func posOTHPG() {
        let input = "POS ATM PURCH OTHPG BIG BAZAAR KOCHI"
        #expect(DescriptionCleaner.clean(input) == "POS - BIG BAZAAR KOCHI")
    }

    @Test("POS OTHPOS extracts merchant")
    func posOTHPOS() {
        let input = "POS ATM PURCH OTHPOS RELIANCE FRESH"
        #expect(DescriptionCleaner.clean(input) == "POS - RELIANCE FRESH")
    }

    @Test("IMPS joins segments")
    func imps() {
        let input = "IMPS/123456789012/NEFT TRANSFER/HDFC BANK"
        #expect(DescriptionCleaner.clean(input) == "IMPS - 123456789012 NEFT TRANSFER HDFC BANK")
    }

    @Test("DEP TFR WEB NETWORK PTY LTD")
    func depTFRAustralia() {
        let input = "DEP TFR 123456 WEB NETWORK PTY LTD"
        #expect(DescriptionCleaner.clean(input) == "DEP TFR - AUSTRALIADC... WEB NETWORK PTY LTD")
    }

    @Test("multi-line block: UPI extracted from concatenated text")
    func multiLineUPI() {
        let input = "WDL TFR UPI/DR/440007378970/JIO Post/YESB/paytm-5381/Paym 0097692162094 AT 70230 CHANGANASSERY"
        #expect(DescriptionCleaner.clean(input) == "UPI/DR - JIO Post")
    }
}
```

- [ ] **Step 2: Run to verify failure**

```bash
xcodebuild -project PDF-to-CSV.xcodeproj -scheme PDF-to-CSV -destination 'platform=macOS' test -only-testing:PDF-to-CSVTests/DescriptionCleanerTests 2>&1 | grep -E "FAILED|error:|BUILD"
```
Expected: build error — `DescriptionCleaner` not defined.

- [ ] **Step 3: Implement DescriptionCleaner**

Create `PDF-to-CSV/Services/DescriptionCleaner.swift`:

```swift
import Foundation

enum DescriptionCleaner {
    static func clean(_ raw: String) -> String {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        if let range = text.range(of: "UPI/") {
            return cleanUPI(String(text[range.lowerBound...]))
        }
        if text.contains("ATM WDL") || text.contains("ATM CASH") {
            return cleanATM(text)
        }
        if text.contains("POS") && (text.contains("OTHPG") || text.contains("OTHPOS")) {
            return cleanPOS(text)
        }
        if let range = text.range(of: "IMPS/") {
            return cleanIMPS(String(text[range.lowerBound...]))
        }
        if text.contains("DEP TFR") && text.contains("WEB NETWORK PTY LTD") {
            return "DEP TFR - AUSTRALIADC... WEB NETWORK PTY LTD"
        }
        return text.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private static func cleanUPI(_ text: String) -> String {
        let parts = text.components(separatedBy: "/")
        guard parts.count >= 2 else { return text }
        let type = parts[1]
        switch type {
        case "REV", "REF":
            let base = upiDRLabel(parts: parts)
            return "\(base) (Refund)"
        case "DR":
            return upiDRLabel(parts: parts)
        case "CR":
            return upiCRLabel(parts: parts, raw: text)
        default:
            return text
        }
    }

    private static func upiDRLabel(parts: [String]) -> String {
        guard parts.count >= 4 else { return "UPI/DR" }
        let payee = parts[3]
        let mapping: [(String, String)] = [
            ("SWIGGY I", "SWIGGY Instamart"),
            ("SWIGGY",   "SWIGGY"),
            ("Amazon P", "Amazon Pay"),
            ("Amazon I", "Amazon"),
            ("NETFLIX",  "NETFLIX"),
            ("Flipkart", "Flipkart"),
            ("Google I", "Google Pay Credit"),
            ("JIO Post", "JIO Post"),
            ("APPLE ME", "Apple Services"),
            ("Crunchyr", "Crunchyroll"),
            ("BSNL Rec", "BSNL Recharge"),
            ("ZEE ENTE", "ZEE ENTERTAINMENT"),
            ("bookmysh", "Bookmyshow"),
            ("BIGTREE",  "Bookmyshow"),
            ("ZOMATO",   "ZOMATO"),
            ("Airtel R", "Airtel Recharge"),
            ("PhonePe",  "PhonePe"),
            ("STAR HEA", "STAR HEALTH"),
        ]
        for (prefix, label) in mapping where payee.hasPrefix(prefix) {
            return "UPI/DR - \(label)"
        }
        return "UPI/DR - \(payee)"
    }

    private static func upiCRLabel(parts: [String], raw: String) -> String {
        guard parts.count >= 4 else { return "UPI/CR" }
        let payee = parts[3]
        let base = "UPI/CR - \(payee)"
        return raw.lowercased().contains("remitly") ? "\(base) (Remitly)" : base
    }

    private static func cleanATM(_ text: String) -> String {
        if let range = text.range(of: " AT ") {
            let location = String(text[range.upperBound...])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return "ATM CASH - \(location)"
        }
        return "ATM CASH"
    }

    private static func cleanPOS(_ text: String) -> String {
        for token in ["OTHPG", "OTHPOS"] {
            if let range = text.range(of: token) {
                let merchant = String(text[range.upperBound...])
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !merchant.isEmpty { return "POS - \(merchant)" }
            }
        }
        return "POS"
    }

    private static func cleanIMPS(_ text: String) -> String {
        let rest = text.hasPrefix("IMPS/") ? String(text.dropFirst(5)) : text
        let parts = rest.components(separatedBy: "/")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return "IMPS - \(parts.joined(separator: " "))"
    }
}
```

- [ ] **Step 4: Run tests to verify they pass**

```bash
xcodebuild -project PDF-to-CSV.xcodeproj -scheme PDF-to-CSV -destination 'platform=macOS' test -only-testing:PDF-to-CSVTests/DescriptionCleanerTests 2>&1 | tail -5
```
Expected: `** TEST SUCCEEDED **`

- [ ] **Step 5: Commit**

```bash
git add PDF-to-CSV/Services/DescriptionCleaner.swift PDF-to-CSVTests/DescriptionCleanerTests.swift
git commit -m "feat: add DescriptionCleaner with payee-mapping rules"
```

---

## Task 4: CSVExporter

**Files:**
- Create: `PDF-to-CSV/Services/CSVExporter.swift`
- Create: `PDF-to-CSVTests/CSVExporterTests.swift`

- [ ] **Step 1: Write the failing tests**

Create `PDF-to-CSVTests/CSVExporterTests.swift`:

```swift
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
}
```

- [ ] **Step 2: Run to verify failure**

```bash
xcodebuild -project PDF-to-CSV.xcodeproj -scheme PDF-to-CSV -destination 'platform=macOS' test -only-testing:PDF-to-CSVTests/CSVExporterTests 2>&1 | grep -E "FAILED|error:|BUILD"
```
Expected: build error — `CSVExporter` not defined.

- [ ] **Step 3: Implement CSVExporter**

Create `PDF-to-CSV/Services/CSVExporter.swift`:

```swift
import AppKit

enum CSVExporter {
    static func generateCSV(from transactions: [Transaction]) -> String {
        var lines = ["Date,Description,Debit,Credit,Balance"]
        for t in transactions {
            let desc = t.description.contains(",") ? "\"\(t.description)\"" : t.description
            lines.append("\(t.date),\(desc),\(t.debit),\(t.credit),\(t.balance)")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func defaultFilename(for transactions: [Transaction]) -> String {
        let first = transactions.first?.date.replacingOccurrences(of: "/", with: "-") ?? "unknown"
        let last  = transactions.last?.date.replacingOccurrences(of: "/", with: "-") ?? "unknown"
        return "transactions_\(first)_\(last).csv"
    }

    @MainActor
    static func export(_ transactions: [Transaction]) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = defaultFilename(for: transactions)
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let csv = generateCSV(from: transactions)
        do {
            try csv.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            // Caller observes error via AppViewModel.toastMessage
            NotificationCenter.default.post(
                name: .csvExportFailed,
                object: error.localizedDescription
            )
            return
        }
        NotificationCenter.default.post(
            name: .csvExportSucceeded,
            object: "\(transactions.count) transactions exported"
        )
    }
}

extension Notification.Name {
    static let csvExportSucceeded = Notification.Name("csvExportSucceeded")
    static let csvExportFailed    = Notification.Name("csvExportFailed")
}
```

- [ ] **Step 4: Run tests to verify they pass**

```bash
xcodebuild -project PDF-to-CSV.xcodeproj -scheme PDF-to-CSV -destination 'platform=macOS' test -only-testing:PDF-to-CSVTests/CSVExporterTests 2>&1 | tail -5
```
Expected: `** TEST SUCCEEDED **`

- [ ] **Step 5: Commit**

```bash
git add PDF-to-CSV/Services/CSVExporter.swift PDF-to-CSVTests/CSVExporterTests.swift
git commit -m "feat: add CSVExporter with CSV generation and NSSavePanel export"
```

---

## Task 5: PDFParser

**Files:**
- Create: `PDF-to-CSV/Services/PDFParser.swift`
- Create: `PDF-to-CSVTests/PDFParserTests.swift`

- [ ] **Step 1: Write the failing tests**

Create `PDF-to-CSVTests/PDFParserTests.swift`:

```swift
import Testing
@testable import PDF_to_CSV

@Suite("PDFParser")
struct PDFParserTests {
    // Synthetic raw text mimicking SBI PDF extraction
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
```

- [ ] **Step 2: Run to verify failure**

```bash
xcodebuild -project PDF-to-CSV.xcodeproj -scheme PDF-to-CSV -destination 'platform=macOS' test -only-testing:PDF-to-CSVTests/PDFParserTests 2>&1 | grep -E "FAILED|error:|BUILD"
```
Expected: build error — `PDFParser` not defined.

- [ ] **Step 3: Implement PDFParser**

Create `PDF-to-CSV/Services/PDFParser.swift`:

```swift
import Foundation
import PDFKit

enum PDFParser {
    enum ParseError: Error {
        case cannotOpenPDF
    }

    // Entry point for real PDFs — called from AppViewModel via Task.detached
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

    // Testable entry point that works on raw text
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

        let blockText = lines.joined(separator: " ")

        if footerKeywords.contains(where: { blockText.contains($0) }) { return nil }

        let dateRegex = /(\d{2}\/\d{2}\/\d{4})/
        guard let dateMatch = lines[0].firstMatch(of: dateRegex) else { return nil }
        let date = String(dateMatch.output.1)

        // Extract all decimal amounts (strip commas)
        let amountRegex = /[\d,]+\.\d{2}/
        let amounts = blockText.matches(of: amountRegex)
            .map { String($0.output).replacingOccurrences(of: ",", with: "") }

        guard amounts.count >= 2 else { return nil }
        let balance   = amounts[amounts.count - 1]
        let txAmount  = amounts[amounts.count - 2]

        let isCredit = blockText.contains("UPI/CR") ||
                       blockText.contains("UPI/REV") ||
                       blockText.contains("UPI/REF") ||
                       (blockText.contains("DEP TFR") && !blockText.contains("UPI/DR"))

        // Build raw description: all lines except date line, excluding the amounts-only tail line
        let descLines = Array(lines.dropFirst())
        let amountsLineRegex = /^[\s\-\+\d\.,]+$/
        let rawDesc = descLines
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
```

- [ ] **Step 4: Run tests to verify they pass**

```bash
xcodebuild -project PDF-to-CSV.xcodeproj -scheme PDF-to-CSV -destination 'platform=macOS' test -only-testing:PDF-to-CSVTests/PDFParserTests 2>&1 | tail -5
```
Expected: `** TEST SUCCEEDED **`

- [ ] **Step 5: Commit**

```bash
git add PDF-to-CSV/Services/PDFParser.swift PDF-to-CSVTests/PDFParserTests.swift
git commit -m "feat: add PDFParser with block-based transaction extraction"
```

---

## Task 6: AppViewModel

**Files:**
- Create: `PDF-to-CSV/AppViewModel.swift`
- Create: `PDF-to-CSVTests/AppViewModelTests.swift`

- [ ] **Step 1: Write the failing tests**

Create `PDF-to-CSVTests/AppViewModelTests.swift`:

```swift
import Testing
@testable import PDF_to_CSV

@Suite("AppViewModel")
@MainActor
struct AppViewModelTests {
    @Test("deduplicates transactions with identical fingerprints across files")
    func deduplication() {
        let t1 = Transaction(id: UUID(), date: "01/04/2026", description: "A",
                             debit: "100.00", credit: "", balance: "900.00")
        let t2 = Transaction(id: UUID(), date: "01/04/2026", description: "A",
                             debit: "100.00", credit: "", balance: "900.00") // same fingerprint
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
```

- [ ] **Step 2: Run to verify failure**

```bash
xcodebuild -project PDF-to-CSV.xcodeproj -scheme PDF-to-CSV -destination 'platform=macOS' test -only-testing:PDF-to-CSVTests/AppViewModelTests 2>&1 | grep -E "FAILED|error:|BUILD"
```
Expected: build error — `AppViewModel` not defined.

- [ ] **Step 3: Implement AppViewModel**

Create `PDF-to-CSV/AppViewModel.swift`:

```swift
import Foundation
import Observation

@Observable
@MainActor
final class AppViewModel {
    var loadedFiles: [LoadedFile] = []
    var transactions: [Transaction] = []
    var isLoading = false
    var errorMessage: String?
    var toastMessage: String?

    init() {
        NotificationCenter.default.addObserver(
            forName: .csvExportSucceeded, object: nil, queue: .main
        ) { [weak self] note in
            self?.toastMessage = note.object as? String
            self?.clearToastAfterDelay()
        }
        NotificationCenter.default.addObserver(
            forName: .csvExportFailed, object: nil, queue: .main
        ) { [weak self] note in
            self?.toastMessage = "Export failed: \(note.object as? String ?? "unknown error")"
            self?.clearToastAfterDelay()
        }
    }

    func importPDFs(_ urls: [URL]) async {
        isLoading = true
        errorMessage = nil
        var newFiles: [LoadedFile] = []
        for url in urls {
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    try PDFParser.parse(url: url)
                }.value
                let file = LoadedFile(
                    id: UUID(),
                    url: url,
                    filename: url.lastPathComponent,
                    pageCount: result.pageCount,
                    transactions: result.transactions
                )
                newFiles.append(file)
            } catch {
                errorMessage = "Could not read \(url.lastPathComponent): \(error.localizedDescription)"
            }
        }
        let allFiles = loadedFiles + newFiles
        mergeFiles(allFiles)
        loadedFiles = allFiles
        isLoading = false
    }

    func mergeFiles(_ files: [LoadedFile]) {
        var seen = Set<String>()
        var merged: [Transaction] = []
        for file in files {
            for t in file.transactions where seen.insert(t.fingerprint).inserted {
                merged.append(t)
            }
        }
        transactions = merged
    }

    func exportCSV() {
        CSVExporter.export(transactions)
    }

    private func clearToastAfterDelay() {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            toastMessage = nil
        }
    }
}
```

- [ ] **Step 4: Run tests to verify they pass**

```bash
xcodebuild -project PDF-to-CSV.xcodeproj -scheme PDF-to-CSV -destination 'platform=macOS' test -only-testing:PDF-to-CSVTests/AppViewModelTests 2>&1 | tail -5
```
Expected: `** TEST SUCCEEDED **`

- [ ] **Step 5: Commit**

```bash
git add PDF-to-CSV/AppViewModel.swift PDF-to-CSVTests/AppViewModelTests.swift
git commit -m "feat: add AppViewModel with deduplication and async PDF import"
```

---

## Task 7: DropZoneView

**Files:**
- Create: `PDF-to-CSV/Views/DropZoneView.swift`

- [ ] **Step 1: Create DropZoneView**

Create `PDF-to-CSV/Views/DropZoneView.swift`:

```swift
import SwiftUI
import UniformTypeIdentifiers

struct DropZoneView: View {
    let loadedFiles: [LoadedFile]
    let onDrop: ([URL]) -> Void

    @State private var isHovering = false

    var body: some View {
        VStack(spacing: 12) {
            if loadedFiles.isEmpty {
                emptyState
            } else {
                fileList
            }
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(
                    isHovering ? Color.accentColor : Color.secondary.opacity(0.4),
                    style: StrokeStyle(lineWidth: 2, dash: [6])
                )
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(isHovering ? Color.accentColor.opacity(0.05) : Color.clear)
                )
        )
        .onDrop(of: [UTType.pdf], isTargeted: $isHovering) { providers in
            Task {
                var urls: [URL] = []
                for provider in providers {
                    if let url = try? await provider.loadItem(
                        forTypeIdentifier: UTType.pdf.identifier,
                        options: nil
                    ) as? URL {
                        urls.append(url)
                    }
                }
                if !urls.isEmpty { onDrop(urls) }
            }
            return true
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "doc.richtext")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text("Drop SBI PDF here")
                .font(.headline)
            Text("or")
                .foregroundStyle(.secondary)
            selectButton
        }
        .padding(.vertical, 20)
    }

    private var fileList: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(loadedFiles) { file in
                HStack {
                    Image(systemName: "doc.fill")
                        .foregroundStyle(.accentColor)
                    Text(file.filename)
                        .lineLimit(1)
                    Spacer()
                    Text("\(file.pageCount)p")
                        .foregroundStyle(.secondary)
                        .font(.caption)
                    Text("\(file.transactions.count) tx")
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.15))
                        .clipShape(Capsule())
                        .font(.caption.bold())
                }
            }
            selectButton
        }
    }

    @State private var showFilePicker = false

    private var selectButton: some View {
        Button("Select PDF…") { showFilePicker = true }
            .fileImporter(
                isPresented: $showFilePicker,
                allowedContentTypes: [.pdf],
                allowsMultipleSelection: true
            ) { result in
                if case .success(let urls) = result { onDrop(urls) }
            }
    }
}
```

- [ ] **Step 2: Build to verify no compile errors**

```bash
xcodebuild -project PDF-to-CSV.xcodeproj -scheme PDF-to-CSV -destination 'platform=macOS' build 2>&1 | tail -5
```
Expected: `** BUILD SUCCEEDED **`

- [ ] **Step 3: Commit**

```bash
git add PDF-to-CSV/Views/DropZoneView.swift
git commit -m "feat: add DropZoneView with drag-drop and file picker"
```

---

## Task 8: TransactionTableView

**Files:**
- Create: `PDF-to-CSV/Views/TransactionTableView.swift`

- [ ] **Step 1: Create TransactionTableView**

Create `PDF-to-CSV/Views/TransactionTableView.swift`:

```swift
import SwiftUI

struct TransactionTableView: View {
    let transactions: [Transaction]
    @State private var selection = Set<Transaction.ID>()
    @State private var sortOrder = [KeyPathComparator(\Transaction.date)]

    var body: some View {
        Table(transactions, selection: $selection, sortOrder: $sortOrder) {
            TableColumn("Date", value: \.date) { t in
                Text(t.date)
                    .font(.system(.body, design: .monospaced))
            }
            .width(min: 90, ideal: 100)

            TableColumn("Description", value: \.description) { t in
                Text(t.description)
                    .lineLimit(1)
            }

            TableColumn("Debit", value: \.debit) { t in
                Text(t.debit.isEmpty ? "" : t.debit)
                    .foregroundStyle(t.debit.isEmpty ? .clear : .red)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .font(.system(.body, design: .monospaced))
            }
            .width(min: 80, ideal: 100)

            TableColumn("Credit", value: \.credit) { t in
                Text(t.credit.isEmpty ? "" : t.credit)
                    .foregroundStyle(t.credit.isEmpty ? .clear : .green)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .font(.system(.body, design: .monospaced))
            }
            .width(min: 80, ideal: 100)

            TableColumn("Balance", value: \.balance) { t in
                Text(t.balance)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .font(.system(.body, design: .monospaced))
            }
            .width(min: 90, ideal: 110)
        }
        .alternatingRowBackgrounds()
    }
}
```

- [ ] **Step 2: Build to verify no compile errors**

```bash
xcodebuild -project PDF-to-CSV.xcodeproj -scheme PDF-to-CSV -destination 'platform=macOS' build 2>&1 | tail -5
```
Expected: `** BUILD SUCCEEDED **`

- [ ] **Step 3: Commit**

```bash
git add PDF-to-CSV/Views/TransactionTableView.swift
git commit -m "feat: add TransactionTableView with colour-coded debit/credit columns"
```

---

## Task 9: ToastView and ContentView

**Files:**
- Create: `PDF-to-CSV/Views/ToastView.swift`
- Replace: `PDF-to-CSV/ContentView.swift`

- [ ] **Step 1: Create ToastView**

Create `PDF-to-CSV/Views/ToastView.swift`:

```swift
import SwiftUI

struct ToastView: View {
    let message: String

    var body: some View {
        Text(message)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: Capsule())
            .shadow(radius: 4)
    }
}
```

- [ ] **Step 2: Replace ContentView**

Replace `PDF-to-CSV/ContentView.swift` with:

```swift
import SwiftUI

struct ContentView: View {
    @State private var viewModel = AppViewModel()

    var body: some View {
        VStack(spacing: 0) {
            DropZoneView(loadedFiles: viewModel.loadedFiles) { urls in
                Task { await viewModel.importPDFs(urls) }
            }
            .padding()
            .frame(minHeight: 140)

            if !viewModel.transactions.isEmpty {
                Divider()
                TransactionTableView(transactions: viewModel.transactions)
            }
        }
        .frame(minWidth: 700, minHeight: 500)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Export CSV") { viewModel.exportCSV() }
                    .disabled(viewModel.transactions.isEmpty)
            }
        }
        .overlay(alignment: .bottom) {
            if let msg = viewModel.toastMessage {
                ToastView(message: msg)
                    .padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .animation(.spring, value: viewModel.toastMessage)
            }
        }
        .overlay {
            if viewModel.isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.ultraThinMaterial)
            }
        }
        .alert("Error", isPresented: .constant(viewModel.errorMessage != nil)) {
            Button("OK") { viewModel.errorMessage = nil }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }
}
```

- [ ] **Step 3: Build to verify no compile errors**

```bash
xcodebuild -project PDF-to-CSV.xcodeproj -scheme PDF-to-CSV -destination 'platform=macOS' build 2>&1 | tail -5
```
Expected: `** BUILD SUCCEEDED **`

- [ ] **Step 4: Commit**

```bash
git add PDF-to-CSV/Views/ToastView.swift PDF-to-CSV/ContentView.swift
git commit -m "feat: add ToastView and main ContentView layout"
```

---

## Task 10: App Entry Point Update

**Files:**
- Replace: `PDF-to-CSV/PDF_to_CSVApp.swift`

- [ ] **Step 1: Update app entry point**

Replace `PDF-to-CSV/PDF_to_CSVApp.swift` with:

```swift
import SwiftUI

@main
struct PDF_to_CSVApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified)
        .defaultSize(width: 900, height: 650)
    }
}
```

- [ ] **Step 2: Final build and test**

```bash
xcodebuild -project PDF-to-CSV.xcodeproj -scheme PDF-to-CSV -destination 'platform=macOS' build 2>&1 | tail -5
```
Expected: `** BUILD SUCCEEDED **`

```bash
xcodebuild -project PDF-to-CSV.xcodeproj -scheme PDF-to-CSV -destination 'platform=macOS' test 2>&1 | tail -10
```
Expected: `** TEST SUCCEEDED **`

- [ ] **Step 3: Final commit**

```bash
git add PDF-to-CSV/PDF_to_CSVApp.swift
git commit -m "feat: complete SBI Statement Converter app"
```

---

## Post-Implementation Checklist

- [ ] Open app in Xcode and run it on macOS
- [ ] Drop a real SBI PDF and verify transaction count
- [ ] Verify debit amounts are red, credits are green
- [ ] Verify Export CSV generates correct filename
- [ ] Open exported CSV in Numbers/Excel and verify 5 columns
- [ ] Test with two overlapping PDFs to verify deduplication
