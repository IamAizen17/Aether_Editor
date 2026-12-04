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

## Recent UI refinements

- The home dock uses a five-slot layout with a centered create action and equal navigation targets.
- Composition preview quality is selected from the top-right composition control. Preview settings explain Auto, Full, Half, Quarter and Eighth in terms of preview workload and relative resolution.
- Composition zoom supports 25%, 50%, 75%, 100% and 200%, pinch adjustment, double-tap reset and a project-level lock in Preview settings.
- The camera menu is reserved for Main Camera and a future 3D Camera. The 3D entry remains unavailable until camera/render support is implemented.
- Custom width and height inputs are shown only for the Custom aspect preset.
- Preview parameter controls use a custom ruler/tick interaction instead of the default system slider.
- Appearance presets include Aether Default, White Theme, OLED-oriented Dark Theme, Eye Protection and Custom interface colours.
- The timeline presentation is being refined toward a layered mobile-editor layout. Current rows still represent imported assets, not editable clips; nonlinear timeline behavior remains deferred to the engine phase.

## Design status

These are product and UI requirements, not claims about implemented application functionality. Each interaction must be validated against the actual app architecture and target devices before release.
