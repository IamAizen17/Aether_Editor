# Bugs and Limitations

This document records confirmed defects separately from unknowns and planned limitations. Do not add speculative bugs as facts.

## Current verified state

The repository's application source, runtime, build configuration, and test suite have not yet been audited in this documentation task. Therefore, no application runtime defects have been confirmed here.

## Known project limitations and unknowns

| Area | Status | Notes |
|---|---|---|
| Application stack | Unknown | Must inspect repository before implementation |
| Runtime/build status | Unverified | No build or runtime test performed in this documentation task |
| Editor UI | Planned | Design requirements are documented; implementation is not established |
| Timeline engine | Unknown | Data model and timebase require inspection/design |
| Transform engine | Planned | Trackpad and precision controls specified; runtime behavior unverified |
| Effects engine | Unknown | Must inspect current renderer and effect architecture |
| FFX parsing | Research in progress | Prior work identified RIFF/RIFX/FaFx investigation; per-variant support requires fixtures |
| AEP parsing | Research required | Must be treated separately from FFX |
| FFX/AEP conversion | Planned research | Parsing does not establish semantic conversion or render parity |
| Export integration | Unknown | Inspect existing compression/encoding implementation |
| Deployment | Undecided | Targets and build pipeline must be discovered |

## Confirmed bugs

No confirmed application bugs have been recorded yet.

Use this template:

### BUG-XXX: Short title

- **Status:** Open / In progress / Fixed / Verified / Deferred
- **Affected version/commit:**
- **Platform/device:**
- **Severity:**
- **Reproduction steps:**
- **Expected behavior:**
- **Actual behavior:**
- **Evidence/logs:**
- **Root cause:**
- **Fix:**
- **Regression test:**
- **Verification:**

## Risk register

These are risks to investigate, not confirmed defects:

- Gesture conflicts between the transform trackpad, preview pan/zoom, timeline scrolling, and bottom-sheet resizing.
- Large projects causing memory pressure, slow preview, or long export times.
- Imported files containing malformed structures, excessive sizes, or hostile paths.
- Loss of unknown metadata during FFX/AEP conversion.
- Differences in coordinate systems, units, timebases, interpolation, color management, and alpha handling.
- GPU/effect availability varying across devices and OS versions.
- Export options that differ by platform codec support.
- Autosave/recovery races during interrupted writes or app termination.

## Triage

Prioritize data loss, crashes, security issues, incorrect exports, and project corruption above cosmetic defects. Every fixed bug requires a regression test where feasible and a verified status before closure.
