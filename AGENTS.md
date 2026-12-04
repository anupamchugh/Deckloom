# Deckloom: Repository Guidelines

Deckloom is a small SwiftUI package of card stacks: stack, fan, open full screen, and a pile that opens into a tap-through deck. It is a library only (no app, no bundle ID), MIT licensed, and this repository is **public**: everything committed or pushed is published.

## Structure

- `Package.swift` is the source of truth: one library product `Deckloom`, target `Sources/Deckloom` (`Deckloom.swift` for stack, fan and open; `DeckloomPile.swift` for the pile and deck), test target `Tests/DeckloomTests`. Swift tools 6.0, iOS 17+, macOS 14+, visionOS 1+, no dependencies.
- There are no tags or releases (10 Nov 2026). The owner's apps (Breakline among them) build against a sibling checkout of this repository by path, so whatever branch that checkout has is what they compile. Keep the public API source-compatible unless the owner asks for a break.
- `README.md` is the user documentation, including the verification status of each mode. Update it in the same commit as any behavior change.

## Build and test

- `swift test` from the repository root runs the XCTest suite `DeckloomTests` on macOS; no simulator needed. Passing: the `Executed N tests, with 0 failures` line, with N quoted.
- The tests cover the pure logic (`DeckSelection`, pile and deck selection, tap zones, Reduce Motion path). Gestures, `matchedGeometryEffect` animations, VoiceOver and haptics are not tested here: say they were not run unless you checked them in an app.
- iOS 18+ uses a UIKit pan for the sideways swipe; iOS 17, macOS and visionOS use a horizontal-only `DragGesture`. A gesture change must keep a vertical drag that starts on a card scrolling its container (commit `716e9f5`).
- Compile the other platforms when you touch platform branches (the `Deckloom` scheme exists; the builds are unverified): `xcodebuild build -scheme Deckloom -destination 'generic/platform=iOS Simulator'` and the same with `generic/platform=visionOS Simulator`.

## Product rules

- Deckloom never deletes, hides, archives or sends anything: pile actions and accessory views call the caller's closures only. Nothing advances on a timer.
- The caller owns all state (selection, `isFanned`, `opened`, `isOpen`); a nil or missing selection shows the first card.

## Commit

- Subjects are a plain sentence saying what a user of the package now gets, for example `Swipe only on sideways drags so a deck inside a scroll view still scrolls`. No bead IDs: this repository has no beads ledger.
- Write nothing private into commits, README or tests: no absolute paths from the owner's machine, account IDs, tokens or personal data. Example content stays generic (`Photo`, `PhotoCard`).
