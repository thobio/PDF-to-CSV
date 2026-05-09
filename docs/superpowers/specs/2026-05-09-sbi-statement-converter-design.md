# SBI Statement Converter — Design Spec

**Date:** 2026-05-09  
**Project:** PDF-to-CSV (Xcode), display name "SBI Statement Converter"  
**Platform:** macOS 26.4+, SwiftUI + AppKit, no third-party dependencies

---

## Overview

A macOS utility app that accepts one or more SBI (State Bank of India) bank statement PDFs, parses their transactions, shows a live preview table, and exports a clean 5-column CSV file.

---

## Architecture

### File Layout (inside existing `PDF-to-CSV/` Xcode group)

```
PDF-to-CSV/
  ├── PDF_to_CSVApp.swift        (renamed display only; @main entry, sets window title)
  ├── ContentView.swift          (root layout orchestrator)
  ├── AppViewModel.swift         (all app state, @Observable)
  ├── Models/
  │   ├── Transaction.swift      (struct, Identifiable, Sendable)
  │   └── LoadedFile.swift       (struct, url + filename + pageCount + transactions)
  ├── Services/
  │   ├── PDFParser.swift        (PDFKit extraction → [Transaction])
  │   ├── DescriptionCleaner.swift (all payee-mapping rules)
  │   └── CSVExporter.swift      (formats → CSV string → NSSavePanel)
  └── Views/
      ├── DropZoneView.swift     (drag-drop zone + Select PDF button)
      └── TransactionTableView.swift (scrollable 5-column preview)
```

App display name set to `SBI Statement Converter` in `Info.plist` (no Xcode project rename needed).

---

## Data Models

### `Transaction`

```swift
struct Transaction: Identifiable, Sendable, Hashable {
    let id: UUID
    let date: String          // "DD/MM/YYYY"
    let description: String   // cleaned human-readable label
    let debit: String         // numeric string or "" (no ₹, no commas)
    let credit: String        // numeric string or "" (no ₹, no commas)
    let balance: String       // numeric string (no CR/DR, no commas)
}
```

Deduplication fingerprint: `date + (debit.isEmpty ? credit : debit) + balance`.

### `LoadedFile`

```swift
struct LoadedFile: Identifiable, Sendable {
    let id: UUID
    let url: URL
    let filename: String
    let pageCount: Int
    let transactions: [Transaction]
}
```

---

## App State — `AppViewModel`

`@Observable` class (main actor):

- `loadedFiles: [LoadedFile]` — all imported PDFs
- `transactions: [Transaction]` — deduplicated, ordered union across all files
- `isLoading: Bool`
- `errorMessage: String?`
- `toastMessage: String?` — transient success/failure export message

Key methods:
- `func importPDFs(_ urls: [URL]) async` — calls `PDFParser` for each, merges, deduplicates
- `func exportCSV()` — calls `CSVExporter`, presents `NSSavePanel`, fires toast

---

## Views

### `ContentView`

Two-panel vertical layout:
1. `DropZoneView` (top, fixed height ~160pt)
2. `TransactionTableView` (bottom, fills remaining space) — hidden until `transactions` is non-empty
3. Toolbar: **Export CSV** button (disabled when `transactions` is empty)
4. Toast overlay anchored to bottom

### `DropZoneView`

- Dashed rounded-rect drop target accepting `public.pdf` UTType
- Overlay: file icon + "Drop SBI PDF here" label; changes border color on hover
- "Select PDF…" button opens `FileImporter` with `allowsMultipleSelection: true`
- After loading: list of filenames with page counts + transaction count badge per file

### `TransactionTableView`

`Table` (macOS native) with 5 columns: Date | Description | Debit | Credit | Balance.  
- Debit column cells: red foreground when non-empty  
- Credit column cells: green foreground when non-empty  
- Alternating row backgrounds via `.alternatingRowBackgrounds()`  
- Selectable rows (single or multi)

---

## Services

### `PDFParser`

```
Input:  URL (PDF file)
Output: (transactions: [Transaction], pageCount: Int)
```

Algorithm:
1. Open `PDFDocument(url:)`, iterate pages, concatenate raw text.
2. Split into lines; scan forward until first line matching `^\d{2}/\d{2}/\d{4}` to skip header.
3. Group lines into transaction blocks: a new block starts whenever a line matches the date regex.
4. For each block:
   a. **Value Date** = first date on line 1 (ignore Post Date on same line).
   b. **Amount extraction**: scan block tail for decimal numbers matching `[\d,]+\.\d{2}`; last = balance, second-to-last = transaction amount.
   c. Strip commas from amounts. Strip trailing `CR`/`DR` from balance.
   d. **Debit/Credit classification**: keywords `WDL`, `ATM WDL`, `POS`, `OTHPG`, `OTHPOS` → debit; `DEP TFR`, `UPI/CR`, `UPI/REV`, `UPI/REF` → credit (refund types also get `(Refund)` appended).
   e. Pass raw description text to `DescriptionCleaner`.
5. Skip the final "Opening Balance / Closing Balance" summary block (detect by absence of a valid transaction amount or presence of the summary keywords).

### `DescriptionCleaner`

Pure static function: `static func clean(_ raw: String) -> String`

Mapping table (ordered, first match wins):

| Pattern in raw text | Output |
|---|---|
| `UPI/DR/.../SWIGGY I/` | `UPI/DR - SWIGGY Instamart` |
| `UPI/DR/.../SWIGGY/` | `UPI/DR - SWIGGY` |
| `UPI/DR/.../Amazon P/` | `UPI/DR - Amazon Pay` |
| `UPI/DR/.../Amazon I/` | `UPI/DR - Amazon` |
| `UPI/DR/.../NETFLIX/` | `UPI/DR - NETFLIX` |
| `UPI/DR/.../Flipkart/` | `UPI/DR - Flipkart` |
| `UPI/DR/.../Google I/` | `UPI/DR - Google Pay Credit` |
| `UPI/DR/.../JIO Post/` | `UPI/DR - JIO Post` |
| `UPI/DR/.../APPLE ME/` | `UPI/DR - Apple Services` |
| `UPI/DR/.../Crunchyr/` | `UPI/DR - Crunchyroll` |
| `UPI/DR/.../BSNL Rec/` | `UPI/DR - BSNL Recharge` |
| `UPI/DR/.../ZEE ENTE/` | `UPI/DR - ZEE ENTERTAINMENT` |
| `UPI/DR/.../bookmysh/` or `BIGTREE` | `UPI/DR - Bookmyshow` |
| `UPI/DR/.../ZOMATO/` | `UPI/DR - ZOMATO` |
| `UPI/DR/.../Airtel R/` | `UPI/DR - Airtel Recharge` |
| `UPI/DR/.../PhonePe/` | `UPI/DR - PhonePe` |
| `UPI/DR/.../STAR HEA/` | `UPI/DR - STAR HEALTH` |
| `UPI/DR/<ref>/<NAME>/` (fallback) | `UPI/DR - <NAME>` (4th `/`-segment) |
| `UPI/CR/...` + `remitly` (case-insensitive) | `UPI/CR - <NAME> (Remitly)` |
| `UPI/CR/<ref>/<NAME>/` (fallback) | `UPI/CR - <NAME>` |
| `UPI/REV/...` or `UPI/REF/...` | base UPI label + ` (Refund)` |
| `ATM WDL` / `ATM CASH` | `ATM CASH - <text after "AT ">` (e.g., "ATM CASH - CHANGANASSERY- INDUSTRIAL ESTATE") |
| `POS` + `OTHPG` or `OTHPOS` | `POS - <text after OTHPG/OTHPOS token>` |
| `IMPS/` | `IMPS - <text after first "/", slash-separated segments joined with space>` |
| `DEP TFR` + `WEB NETWORK PTY LTD` | `DEP TFR - AUSTRALIADC... WEB NETWORK PTY LTD` |
| (no match) | raw text, whitespace-collapsed |

### `CSVExporter`

```
Input:  [Transaction]
Output: writes file via NSSavePanel
```

- Header row: `Date,Description,Debit,Credit,Balance`
- Default filename: `transactions_<DD-MM-YYYY>_<DD-MM-YYYY>.csv` (first and last transaction dates)
- Each value is quoted with `"` if it contains a comma
- On success: sets `AppViewModel.toastMessage = "Exported \(count) transactions"`
- On failure: sets `AppViewModel.toastMessage = "Export failed: \(error.localizedDescription)"`

---

## Edge Cases

| Scenario | Handling |
|---|---|
| UPI/REV or UPI/REF | Classified as credit, description gets `(Refund)` suffix |
| Same-day multiple transactions | Preserved in PDF page order |
| Multiple PDFs, overlapping date range | Deduplicate by `(date + amount + balance)` fingerprint |
| Amounts with Indian comma formatting `1,00,000.00` | Strip all commas before storing |
| Footer summary row | Detected by keywords ("Opening Balance", "Closing Balance") and skipped |
| Header pages | Skipped by scanning forward to first `^\d{2}/\d{2}/\d{4}` match |
| Empty PDF / no transactions found | Show error message in `AppViewModel.errorMessage` |

---

## Error Handling

- PDF open failure → `AppViewModel.errorMessage` displayed inline
- No transactions found → `AppViewModel.errorMessage = "No transactions found in <filename>"`
- Export write failure → toast notification

---

## Testing

- `DescriptionCleaner`: unit-test each mapping rule with known inputs  
- `PDFParser`: integration test with a real SBI PDF sample  
- `CSVExporter`: unit-test CSV formatting (quoting, header, filename generation)  
- `AppViewModel`: test deduplication logic with overlapping transaction sets

---

## Out of Scope

- Non-SBI bank statements  
- PDF password protection  
- iCloud sync or document-based window model  
- Editing transactions in the preview table
