# Aether Editor Task Ledger

This file is the durable project task tracker. Keep it current whenever work starts, changes scope, becomes blocked, or is completed. Do not mark a task complete without evidence.

## Status definitions

- **Planned:** accepted scope, not started.
- **In progress:** implementation or investigation has started.
- **Blocked:** cannot proceed; the blocker and required decision are recorded.
- **Implemented:** code exists, but required verification may still be incomplete.
- **Verified:** implementation and relevant checks passed; evidence is recorded.
- **Deferred:** intentionally postponed with a reason.

## Current repository baseline

- [x] Confirm the target repository: `IamAizen17/Aether_Editor`.
- [x] Confirm the default branch is `main`.
- [x] Establish project documentation and agent workflow.
- [ ] Inspect the full repository tree and all existing branches before application implementation.
- [ ] Identify the actual language, framework, platform targets, build tooling, and current runnable entry point.
- [ ] Record the verified baseline build/test commands.

## Phase 1: Product and UI specification

- [x] Record bottom contextual dock direction.
- [x] Record layer-tap contextual bottom sheet.
- [x] Record compact and dedicated transform modes.
- [x] Record expandable timeline modes.
- [x] Record precision ruler-style property controls.
- [ ] Specify the complete main editor layout and responsive behavior.
- [ ] Specify contextual sheet states, gestures, dismissal, and accessibility.
- [ ] Specify transform trackpad gesture mapping, precision, snapping, and numeric entry.
- [ ] Specify ruler slider scale, tick density, precision, keyboard entry, and keyframe integration.
- [ ] Specify layer model, selection rules, grouping, precompositions, and timeline interactions.
- [ ] Specify effect browser, effect stack, inspector, and preset-import UX.
- [ ] Specify graph editor and keyframe manipulation.
- [ ] Specify media, text, shape, mask, audio, project, export, and settings screens.
- [ ] Review the design against supported device sizes and orientation behavior.

## Phase 2: Repository and technical discovery

- [ ] Inspect every tracked source/configuration file.
- [ ] Map app entry points, navigation, state management, rendering, storage, and export paths.
- [ ] Identify existing compression/FFmpeg implementation and its public interfaces.
- [ ] Identify current persistence model and project format.
- [ ] Identify platform constraints and minimum supported OS/device.
- [ ] Identify CI, lint, formatting, static analysis, and test commands.
- [ ] Record architectural findings in `docs/architecture.md`.

## Phase 3: Editing foundation

- [ ] Define composition, media asset, layer, track, keyframe, effect, and project domain models.
- [ ] Define a deterministic timeline timebase and frame/time conversion rules.
- [ ] Implement project lifecycle and safe persistence.
- [ ] Implement preview/render coordination and cancellation.
- [ ] Implement layer selection and contextual bottom sheet.
- [ ] Implement bottom contextual dock and panel routing.
- [ ] Implement expandable timeline and playhead.
- [ ] Implement undo/redo command history.
- [ ] Implement selection, snapping, and touch gesture arbitration.

## Phase 4: Transform and animation

- [ ] Implement compact transform inspector.
- [ ] Implement dedicated transform workspace.
- [ ] Implement continuous position trackpad input.
- [ ] Implement scale linking and independent dimensions.
- [ ] Implement rotation and anchor-point editing.
- [ ] Implement precision ruler controls and exact numeric input.
- [ ] Implement property keyframes.
- [ ] Implement value graph and velocity graph.
- [ ] Implement temporal and spatial interpolation where supported.
- [ ] Add deterministic tests for coordinate, interpolation, and time conversion math.

## Phase 5: Effects and interchange research

- [ ] Build a sample corpus with provenance and hashes.
- [ ] Document observed FFX container variants and record boundaries.
- [ ] Implement/validate parser fixtures for each supported FFX variant.
- [ ] Preserve unknown records and raw bytes during parsing.
- [ ] Document keyframe, interpolation, expression, and effect parameter mapping.
- [ ] Investigate AEP container structure without assuming it is equivalent to FFX.
- [ ] Define an intermediate representation independent of source format.
- [ ] Define conversion capability levels and explicit unsupported-feature reporting.
- [ ] Implement round-trip and differential tests where safe and meaningful.
- [ ] Separate parsing, semantic conversion, effect evaluation, and rendering.

## Phase 6: Export and release

- [ ] Define export profiles and codec/container support based on platform capabilities.
- [ ] Integrate the existing compression/encoding engine only after compatibility review.
- [ ] Implement export queue, progress, cancellation, recovery, and error reporting.
- [ ] Define resource limits and performance profiling targets.
- [ ] Add CI validation and release checks.
- [ ] Document signed/reproducible release artifacts and deployment targets.
- [ ] Complete a release-readiness review.

## Active task

**Documentation foundation**

- Status: Verified
- Scope: README, task ledger, agent instructions, design overview, docs index, workflow, research plan, known limitations, architecture, testing, deployment, version history, and ignore rules.
- Verification: Confirm all created paths and review the resulting commit/tree after writing.

## Decision log

Record decisions with date, context, decision, alternatives, and consequences in the relevant document. Do not silently reverse an accepted decision. If new evidence requires a change, explain it and update affected documents and tasks together.
