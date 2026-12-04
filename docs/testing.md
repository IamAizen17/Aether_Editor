# Testing and Verification Strategy

## Current state

The application's test framework and executable commands have not yet been identified. Discover them from the repository before adding framework-specific commands to this document.

## Test layers

### Unit tests
- Binary readers, container bounds, byte order, and record parsing.
- Property decoding and normalization.
- Timeline timebase and frame conversion.
- Transform coordinate mapping and scale/rotation math.
- Keyframe evaluation and interpolation.
- Effect parameter validation.
- Project serialization and migration.

### Parser and interchange tests
- Golden fixtures for each confirmed FFX variant.
- AEP fixtures only when sample provenance and handling permit.
- Truncated, malformed, oversized, and unknown records.
- Unknown metadata preservation.
- Deterministic parsing and bounded resource use.
- Conversion diagnostics and unsupported-feature reporting.
- Round-trip tests for Aether's own project format.

### UI tests
- Layer tap and contextual bottom-sheet appearance.
- Sheet compact/expanded/dedicated transitions.
- Dock selection and contextual panel changes.
- Transform trackpad drag and numeric entry.
- Ruler slider drag, sensitivity, snapping, and direct entry.
- Keyframe add/select/move/delete.
- Timeline resize, scroll, pinch zoom, and full-screen transition.
- Accessibility and safe-area behavior.

### Integration tests
- Project create/open/save/recovery.
- Media import and lifecycle.
- Preview updates after property/keyframe changes.
- Effect stack ordering and parameter persistence.
- Export queue, progress, cancellation, and recovery.

### Device/runtime tests
- Supported device sizes and orientations.
- Low-memory behavior and large timelines.
- Long compositions and many layers.
- GPU capability differences.
- Background/foreground transitions.
- Interrupted exports and app termination.

## Test quality requirements

- Tests must assert behavior, not implementation details unnecessarily.
- Use deterministic fixtures and fixed timebases.
- Avoid brittle visual snapshots as the only validation.
- Keep test assets small and legally usable.
- Add a regression test for every fixed defect where feasible.
- Record skipped tests and their reason.
- Never report an unexecuted test as passing.

## Verification record template

- **Commit/branch:**
- **Environment:**
- **Command:**
- **Result:** Pass / Fail / Skipped
- **Output/evidence:**
- **Known limitation:**
