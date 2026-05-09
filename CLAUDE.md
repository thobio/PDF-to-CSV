# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

macOS app (SwiftUI, Swift 5.0, macOS 26.4+) that converts PDF files to CSV format. Currently at skeleton stage — `ContentView.swift` is boilerplate only.

## Build & Run

Open `PDF-to-CSV.xcodeproj` in Xcode and run, or via CLI:

```bash
# Build
xcodebuild -project PDF-to-CSV.xcodeproj -scheme PDF-to-CSV -configuration Debug build

# Run tests
xcodebuild -project PDF-to-CSV.xcodeproj -scheme PDF-to-CSV test

# Run a single test class
xcodebuild -project PDF-to-CSV.xcodeproj -scheme PDF-to-CSV test -only-testing:PDF-to-CSVTests/YourTestClass
```

## Architecture

Planned feature flow: user drops/selects a PDF → app parses it → extracted table data → exported as CSV.

Use this layered structure as the app grows:

- **Views** (`*View.swift`) — SwiftUI views, no business logic
- **ViewModels** (`*ViewModel.swift`) — `@Observable` classes driving view state
- **Services** (`*Service.swift`) — PDF parsing (`PDFKit`), CSV generation, file I/O
- **Models** (`*.swift`) — `struct`-based value types for domain data

### Key Apple Frameworks

- `PDFKit` — PDF rendering and text/page extraction
- `UniformTypeIdentifiers` — file type declarations for drag-and-drop and open panel
- `AppKit` / `SwiftUI` — macOS UI

## Swift Conventions

- Prefer `let` over `var`; use `struct` over `class` unless reference semantics are needed
- Use `async/await` with actors for shared mutable state (e.g., a parsing queue)
- Use typed throws (`throws(MyError)`) for service-layer errors
- Use `os.Logger` — not `print()` — for logging
- Secrets/keys go in Keychain or `.xcconfig`, never in source
