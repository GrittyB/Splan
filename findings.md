# Findings

## Current Codebase State
- All source files under `Sources/SMPlan` are now implemented; a grep for `TODO: Phase` and `fatalError(` returns no remaining placeholders in `Sources` or `Tests`.
- The app builds in both debug and release, and `build/SMPlan.app` is generated successfully through `./build.sh`.

## Key Spec Constraints
- Scheduling algorithm is the critical foundation: Phase A lock done/active, Phase B partition by fixed-start anchors, Phase C distribute within segments.
- Flexible activity compression uses inverse-weight pressure with cascading skip under `15` minutes.
- JSON storage must be atomic through `.tmp` write plus rename/replace.
- Export must replace only marker-delimited blocks and preserve user-authored content.

## Likely Integration Risks
- `NotificationService` now stores a weak `PlanViewModel` reference for action routing; this works but remains a runtime coupling point worth revisiting if the app grows.
- Window activation and some keyboard shortcuts are implemented through SwiftUI hidden buttons plus AppKit focus helpers, which is pragmatic but not as robust as a dedicated commands/AppKit event layer.
- Manual `skipped` activities are now excluded from future segment allocation so they stay skipped and release time, which matches user expectations better than the original pseudocode.
