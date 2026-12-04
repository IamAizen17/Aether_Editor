# Aether Editor Design

Aether is a mobile-first video and motion-graphics editor with a touch-optimized workflow and a professional compositing toolset.

## Design direction

- Interaction inspiration: Alight Motion's mobile editing workflow and contextual layer controls.
- Capability inspiration: desktop compositing and animation applications, including After Effects.
- Visual identity: original Aether styling, AMOLED dark surfaces, restrained emerald accents, and precision blue interaction indicators where useful.
- Primary design goal: expose advanced controls without turning the mobile editor into a crowded desktop interface.

## Approved interaction decisions

1. A bottom contextual dock is the primary editing navigation.
2. Tapping a timeline layer opens a contextual bottom sheet, based on the user's first supplied reference.
3. Transform offers both compact inline controls and a dedicated workspace.
4. The timeline supports compact, expanded, and full-screen modes.
5. Property sliders use a ruler/tick-mark design with a fixed center indicator, based on the user's second supplied reference.
6. Transform includes a continuous position trackpad, linked/independent scale, rotation, and anchor-point controls.

## Detailed specification

The full UI specification, interaction states, panel inventory, and acceptance criteria are maintained in [docs/design.md](docs/design.md).

## Design status

These are product and UI requirements, not claims about implemented application functionality. Each interaction must be validated against the actual app architecture and target devices before release.
