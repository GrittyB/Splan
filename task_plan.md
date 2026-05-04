# Task Plan

## Goal
Implement the concrete functionality described in `SPEC.md` on top of the existing SwiftUI/SPM scaffold, prioritizing correctness of the scheduling core and enough UI/integration behavior for the app to run and be verifiable.

## Context
- Repository is a plain directory, not a git repository.
- Previous session created the project scaffold and test file placeholders.
- Current session owns filling in the implementation and updating tests.

## Phases
- [complete] Phase 1: implemented models, utilities, JSON storage, scheduler, and core tests.
- [complete] Phase 2: implemented app state, view model lifecycle, and base UI rendering.
- [complete] Phase 3: implemented editing operations, undo/redo, and edit sheet.
- [complete] Phase 4: implemented execution tracking and runtime recalc flow.
- [complete] Phase 5: implemented menu bar, notifications, and hotkeys.
- [complete] Phase 6: implemented Markdown export, remaining tests, and full verification.

## Decisions
- Follow `SPEC.md` as the source of truth and avoid extra design work unless code realities force a small deviation.
- Implement the dependency chain from core logic outward so the UI builds on tested behavior.
- Keep user-facing behavior in Chinese as required by the spec.

## Errors Encountered
- `git status --short` failed because `/Users/oioihhh/Code/SPlan` is not a git repository.
- Local Command Line Tools environment did not expose built-in `XCTest` or `Testing` modules to SwiftPM test targets, so the test target now depends explicitly on the official `swift-testing` package.
