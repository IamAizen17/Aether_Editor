# Aether Editor

Aether is a mobile-first video and motion-graphics editor planned around an efficient layer-based workflow, expressive animation controls, and an extensible effects system.

The interface direction is inspired by the interaction patterns of Alight Motion and the compositing capabilities of desktop tools such as Adobe After Effects. Aether must have its own visual identity and implementation. Inspiration is not permission to copy proprietary assets, source code, or protected interface artwork.

> **Project status:** Early project setup and product design. The repository's implementation stack, runnable application, rendering backend, and release targets must be inspected and verified before they are described as implemented.

## Product priorities

- A compact, bottom contextual editing dock.
- Layer selection that opens a contextual bottom sheet.
- An expandable timeline with compact, expanded, and full-screen modes.
- Transform controls in both compact and dedicated workspaces.
- A touch-driven position trackpad and precision ruler controls.
- A graph editor with value and velocity graph workflows.
- An effect browser, reorderable effect stack, and parameter inspector.
- A project and export workflow that can reuse the existing compression/encoding work where technically compatible.
- A documented research path for Adobe After Effects FFX presets, AEP projects, parsing, and conversion.

## Current design decisions

- Dock: bottom contextual dock.
- Transform: compact inline controls and a dedicated transform workspace.
- Timeline: expandable timeline.
- Layer tap: opens a contextual bottom sheet.
- Property controls: precision ruler-style sliders with a fixed indicator, major/minor ticks, exact numeric entry, keyframe access, and interpolation access.
- Visual direction: AMOLED dark surfaces with an emerald accent; the ruler's active indicator/value may use a contrasting blue accent as shown in the supplied reference.

See [Design.md](Design.md) for the design entry point and [docs/design.md](docs/design.md) for the detailed specification.

## Documentation

| Document | Purpose |
|---|---|
| [TASK.md](TASK.md) | Current task ledger, priorities, and completion criteria |
| [AGENT.md](AGENT.md) | Mandatory operating instructions for coding agents |
| [Design.md](Design.md) | Design overview and links to detailed UI decisions |
| [docs/design.md](docs/design.md) | UI architecture, interaction rules, and component requirements |
| [docs/architecture.md](docs/architecture.md) | Architecture decisions and areas requiring repository inspection |
| [docs/workflow.md](docs/workflow.md) | Development, review, and task-completion workflow |
| [docs/research.md](docs/research.md) | FFX, AEP, parsing, intermediate representation, and conversion research |
| [docs/bugs-and-limitations.md](docs/bugs-and-limitations.md) | Verified issues, unknowns, and current limitations |
| [docs/testing.md](docs/testing.md) | Validation strategy and test expectations |
| [docs/deployment.md](docs/deployment.md) | Environment setup, build, deployment, and release guidance |
| [docs/version-history.md](docs/version-history.md) | Project change history |

## Working on Aether

1. Read [AGENT.md](AGENT.md) before changing project files.
2. Read [TASK.md](TASK.md) and the relevant design/research documents.
3. Inspect the actual codebase, dependencies, and target platform before choosing an implementation.
4. Update the task ledger as work progresses.
5. Run the relevant checks and record their real results.

Do not infer that a feature exists because it appears in the design documents. Planned, in-progress, implemented, and verified features must remain clearly distinguished.

## Project maturity

This repository currently contains project documentation and an initial README. No application build, deployment, or runtime capability is claimed by this documentation commit.
