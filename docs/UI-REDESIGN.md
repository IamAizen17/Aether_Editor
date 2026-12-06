# Aether Studio UI Redesign

## Direction

Refresh the existing SwiftUI application into a compact, native-feeling motion-design studio. Preserve the current editing, project persistence, import/export, render queue, effects, font, and timeline engines. The redesign changes presentation and interaction structure; it must not replace working engine behavior with visual-only controls.

## Visual system

- Stage: #111113
- App base: #15171B
- Panels: #1D2026
- Cards: #252932
- Controls: #2F3440
- Hairline borders: #2A2E38
- Primary ink: #F2F4F8
- Signature accent: #1AD69B
- Text/icons on accent: #061A13

All dimensions are authored in SwiftUI points. Chrome remains fixed-size where practical; preview, content and timeline regions use flexible layout so compact iPhones and Pro Max devices remain usable. Maintain iOS 16 compatibility.

## Navigation

Replace the current four-item dock with five destinations: Home, Packs, Create, Projects and Settings. The center Create action is a raised 56-point mint circular button. Show live render-queue state in the shared page header and provide direct access to project-package import.

## Pre-editor pages

- Home: quick-start aspect presets, recent-project carousel, installed effect packs and saved presets.
- Projects: searchable, sortable horizontal project rows, package import, context actions and multi-selection.
- Packs: installed Metal effect packages and saved layer presets, including ABI compatibility and package import.
- Settings: reorganized engine, memory, effects, fonts, cache/render queue and ergonomics sections while preserving existing preferences and diagnostics.
- New Project: compact project/element creation flow with aspect, resolution, frame rate, background and proxy/color-space options where supported.

## Editor workspace

Keep the current playback, preview, timeline and render engines. Rework the editor chrome, transport controls, timeline gutters, selected-layer actions and inspector drawers in incremental phases. Every visible control must call an existing engine action or be clearly disabled/omitted until its implementation exists.

## Delivery phases

1. Design tokens, app shell, navigation, render queue access and shared page header.
2. Home, Projects, Packs and New Project.
3. Settings organization and diagnostics access.
4. Idle editor, transport, timeline and add-layer surface.
5. Selected-layer grid, multi-selection and inspector drawers.
6. Export and render queue presentation, accessibility and adaptive-layout polish.

## Validation

After each phase, run the iOS Simulator build and full test suite. While CI is running, audit adjacent code, document findings and prepare the next isolated phase. Fix regressions before continuing. UI changes must preserve project file compatibility and existing engine behavior.
