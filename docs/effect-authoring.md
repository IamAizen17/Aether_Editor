# Aether Effect Authoring Guide

This guide describes the current build-time and user-installed effect package workflow. It records the ABI v2 typed-control path and the effect-panel interaction model. ABI v1 packages remain supported for compatibility.

## 1. Create one package per effect

An effect package is a directory ending in `.aethereffect`:

```text
AetherEffects/
  my-effect.aethereffect/
    effects.json
    shader.metal
    preview.png
```

- `effects.json` is the manifest and is required.
- `shader.metal` contains the Metal kernel and is required.
- `preview.png` is an optional library thumbnail.
- The directory must not contain nested folders, symbolic links or undeclared files.
- Keep one effect per package. Do not put an entire effect suite into one shader package.

For a built-in effect, place the package under `AetherEffects/`. The XcodeGen project copies the directory into the app and test bundles. Runtime discovery validates, stages, installs and compiles bundled packages automatically. A new built-in effect should not require a new Swift enum case or renderer switch.

For an external effect, import the `.aethereffect` directory from the Effects library.

## 2. Current manifest v1

```json
{
  "schemaVersion": 1,
  "shaderContractVersion": 1,
  "id": "com.example.edge-glow",
  "name": "Edge Glow",
  "category": "Color & Light",
  "version": "1.0.0",
  "description": "Adds a controllable glow around bright edges while preserving the source layer.",
  "entryPoint": "aether_main",
  "shaderFile": "shader.metal",
  "previewFile": "preview.png",
  "parameters": [
    {
      "key": "radius",
      "title": "Radius",
      "defaultValue": 12.0,
      "minimum": 0.0,
      "maximum": 80.0,
      "step": 0.5,
      "unit": "px"
    }
  ]
}
```

Manifest requirements:

- `id` is a stable reverse-domain identifier. Never change it after release.
- `name` is the user-facing effect name.
- `category` places the effect in the effect browser.
- `description` explains what the effect does, its visible result and its intended layer compatibility.
- `version` changes whenever shader behavior or parameter schema changes.
- `key` is the stable machine identifier for one parameter.
- `title` is the user-facing parameter label. Preserve the public effect's exact label, capitalization, punctuation and units when matching an After Effects or Alight Motion effect.
- Parameter array order is ABI v1 buffer order. Do not reorder it in an existing package version.
- Parameter values must be finite and within the declared range.
- ABI v1 supports at most 32 scalar Float32 parameters. It does not yet support colour, toggle, point, enum, path, layer-reference or grouped controls.

A parameter key and title are not interchangeable. Keep a stable machine key even when the displayed label contains spaces, punctuation or symbols.

## 3. Metal shader contract v1

Use the exact entry-point signature and binding layout:

```metal
#include <metal_stdlib>
using namespace metal;

kernel void aether_main(
    texture2d<half, access::read> inputTexture [[texture(0)]],
    texture2d<half, access::write> outputTexture [[texture(1)]],
    constant float *parameters [[buffer(0)]],
    uint2 position [[thread_position_in_grid]]
) {
    if (position.x >= outputTexture.get_width() ||
        position.y >= outputTexture.get_height()) {
        return;
    }

    const float amount = clamp(parameters[0], 0.0, 80.0);
    const half4 source = inputTexture.read(position);
    outputTexture.write(source, position);
}
```

ABI v1 rules:

- Texture 0 is the read-only input.
- Texture 1 is the write-only output.
- Both textures have matching dimensions. Preview uses `.bgra8Unorm`; final/export uses `.rgba16Float`.
- Buffer 0 contains 32 Float32 values, in manifest parameter order. Unused slots are zero.
- Coordinates start at the top-left and are integer pixel coordinates.
- Pixels are linear-sRGB, premultiplied-alpha RGBA.
- Every shader must bounds-check before accessing textures.
- Do not assume in-place input/output aliasing.
- Package discovery isolates malformed metadata and shader compilation failures to the affected package. The package is logged and skipped while healthy packages continue loading.
- If a package fails during rendering, Aether retries the stack per effect, skips only the failing package instance, and continues with subsequent effects. Never publish a partially written output from a failed kernel.

For alpha-safe colour work, unpremultiply only when alpha is non-zero, operate on straight RGB, then premultiply again before writing. Spatial effects must define edge sampling behavior and must not read outside the valid input extent.

## 3.1 ABI v2 typed controls and live effect-panel behavior

ABI v2 supports typed float, integer, boolean, angle, colour, point, 3D point, enumeration, path and layer-reference values. A path parameter is packed into the separate pathPoints buffer; its record stores the point count and payload offset. Current path values are normalized to 0...1 and require strictly increasing X coordinates; the built-in Curves package uses this contract for its draggable RGB curve. A future arbitrary vector-path control will need a distinct path constraint/type.

The Effects panel provides:
- Snapped ruler sliders that update the bound parameter during every drag-change callback and emit selection haptics when crossing a step.
- Aether toggle styling for boolean controls and effect enablement.
- A circular hue/saturation picker for colour parameters.
- Three tonal colour wheels for Color Balance Shadows, Midtones and Highlights.
- A point-curve editor for path parameters. Curve edits are sent to the effect instance during dragging, not on release.
- A 50/50 original/effected preview using the selected source: Current Frame, Project Thumbnail or Aether Default.

A malformed package, failed Metal compilation or duplicate package identifier is isolated to that package. Discovery records a diagnostic, exposes the skipped-package summary in the Effects library and continues with healthy packages. At runtime, a failing package instance is skipped without preventing later effects from rendering. The Effects panel invalidates the compositor's compiled-package caches when the installed package library actually changes; parameter drags do not trigger package recompilation. Never construct a dictionary with uniqueKeysWithValues from untrusted package identifiers; validate uniqueness first.

## 4. Parameter naming and host behavior

After Effects does not impose one universal parameter list for every effect. Each effect declares its own parameter definitions and types. The public SDK includes float sliders, angles, checkboxes, colours, points, pop-up menus, layer references, paths, buttons, parameter groups and 3D points. Parameter values are time-varying streams; the host manages interpolation and supplies values for the requested render time.

The native plug-in lifecycle is selector-driven. Global setup declares capabilities; parameter setup declares the effect's controls; sequence setup/flattening manages per-instance state; render executes the frame; SmartFX uses separate pre-render and render selectors; parameter-change selectors update dependent UI. Aether does not load native AE plug-ins. It adopts the lifecycle boundaries as host concepts: validate package, install/version it, bind typed parameters, evaluate animation, plan required render inputs, dispatch, then publish the completed frame.

AE parameter IDs are stable identifiers, not display labels. Adobe explicitly recommends keeping an ID stable when reordering parameters across plug-in versions. Its native parameter-name field is fixed-width; Aether should not inherit that legacy limit. Aether's manifest must use unrestricted display titles and stable machine keys. AE also distinguishes controls that cannot vary over time from values that cannot be interpolated; future Aether typed parameters need separate `animatable` and `interpolation` declarations rather than treating every value as a continuous slider.

Alight Motion likewise exposes effect-specific properties rather than one shared parameter schema. Its official guides document the exact labels, ranges, defaults and usage of individual effects. Match those public values where Aether implements the same effect. Do not guess from a similarly named Core Image filter.

Examples from the public Alight Motion guides:

| Effect | Parameter label | Public range | Default |
|---|---|---:|---:|
| Brightness / Contrast | Brightness | -100% to +100% | +0% |
| Brightness / Contrast | Contrast | -100% to +300% | +0% |
| Motion Blur | Tune | 0 to 4 | 1 |
| Motion Blur | Position | On / Off | On |
| Motion Blur | Scale | On / Off | On |
| Motion Blur | Angle | On / Off | On |
| Soft Glow | Diffusion | 0 to 2 | 0.1 |
| Soft Glow | Brightness | 0% to 200% | 100% |
| Soft Glow | Contrast | 0% to 100% | 20% |
| Soft Glow | Highlights | 0% to 100% | 50% |
| Soft Glow | Blend | 0% to 100% | 25% |
| Soft Glow | Alpha | 0% to 100% | 100% |
| Soft Glow | Outer Glow | 0% to 100% | 0% |

The full parameter definitions for Soft Glow also include a Color control. Aether's v1 scalar ABI cannot represent that control faithfully; do not flatten a colour picker into a fake numeric slider. Wait for typed parameter support.

The current Aether Brightness / Contrast implementation is not yet parameter-compatible with the public Alight Motion guide: it uses a neutral contrast factor of 1 and a 0-to-3 range, while the guide uses a neutral **Contrast** value of +0% and a -100% to +300% range. The effect recreation phase must implement an explicit value mapping and preserve the public labels/defaults/ranges. Do not simply rename the existing Core Image control.

Motion Blur is a temporal effect, not a conventional single-frame blur. Its public **Tune**, **Position**, **Scale**, and **Angle** controls operate on actual layer transform motion between frames; its output depends on frame rate and temporal sampling. ABI v1 receives only one input image and scalar parameters, so it cannot faithfully reproduce this behavior. It needs a temporal render contract with frame look-back/look-ahead and evaluated transform samples.

Soft Glow's **Color** is a colour parameter and its **Outer Glow** can extend outside the source layer. A faithful implementation therefore needs typed colour support, alpha-aware compositing and declared output/input bounds. The current v1 full-frame, same-size ABI cannot safely express arbitrary bounds expansion.

For future typed parameters, the manifest should represent at least:

- Float/slider: default, minimum, maximum, step, precision and unit.
- Angle: degrees, range, wrap behavior and whether multiple revolutions are allowed.
- Toggle: boolean default and interpolation policy.
- Colour: RGBA default, colour space and alpha policy.
- Point: X/Y values, coordinate space and origin.
- Enum: stable option IDs and user-facing labels.
- Layer reference: allowed source types and missing-reference behavior.
- Group: label, stable ID, order and collapsed default.
- Button: action ID and whether it mutates project state.
- Path: path schema and supported editing operations.

Parameter IDs and order must be versioned. If a parameter is renamed visually, preserve its machine key. If its meaning, units or interpretation changes, add a migration or increment the effect's major version.

## 5. Animation and effect stacks

Each effect instance owns its own parameter values and keyframes. The host evaluates animated values at the composition frame before packing shader parameters. The shader should be a deterministic function of the input texture, evaluated parameters and declared frame context.

The target effect stack follows these rules, matching Alight Motion's public per-effect and whole-stack copy/paste workflows:

1. All built-in and third-party effects appear in one ordered stack.
2. Stack order is explicit and preserved by save/load, duplicate, copy/paste and export.
3. Every effect instance has a stable instance ID and package ID/version.
4. Each instance stores its own parameter values and parameter keyframes.
5. Copy/paste duplicates the full effect instance, including keyframes, enabled state and parameter values.
6. Reordering an effect changes the render graph order and cache identity.
7. Unsupported or missing package versions produce an actionable error. They must not silently fall back to a different effect.
8. Copy Effect duplicates one complete effect instance; Copy Effects duplicates the ordered stack. Both operations preserve parameter values, keyframes and enabled state.

## 6. Rendering and performance contract

After Effects SmartFX separates render planning from pixel execution. Its pre-render phase declares which input regions are needed and the output bounds; the render phase may access only the inputs checked out during pre-render. This avoids processing full frames when an effect only needs a region. Aether ABI v1 is full-frame and does not yet express input-region expansion or output-bound changes.

After Effects multi-frame rendering is a separate capability from GPU rendering. Effects only opt into concurrent frame rendering when they are thread-safe. Shared mutable render state must be avoided or synchronized, and expensive derived data should use a cache with a complete identity.

Aether package authoring requirements:

- Keep kernels stateless across frames.
- Do not use hidden global mutable state.
- Include every render-affecting parameter in cache identity.
- Declare temporal dependencies and frame look-back/look-ahead before implementing temporal effects.
- Declare whether an effect changes output bounds.
- Keep source textures alive until GPU work completes.
- Handle cancellation and failed command buffers without exposing partial output.
- Do not claim GPU, multi-frame or deterministic capabilities unless the host has verified them.

## 7. Preview performance guidance

Alight Motion's public iOS performance guidance recommends avoiding unnecessary 4K work, matching source resolution/frame rate to the composition, limiting heavy blur/glow/shadow effects on many simultaneous layers, and disabling nonessential layers while editing. It notes that iOS automatically manages preview resolution. Aether therefore keeps export quality independent from preview quality, uses memory/thermal-aware Auto preview sizing, and should profile actual frame time before raising resolution. Do not promise a fixed frame rate based only on the device model.

## 8. Build, install and test

For a bundled effect:

1. Create the package directory under `AetherEffects/`.
2. Add `effects.json` and `shader.metal`.
3. Add a static `preview.png` if the library needs a thumbnail.
4. Validate the manifest and shader ABI.
5. Build the app and test bundle. XcodeGen must include the package resources.
6. Confirm runtime discovery installs the package and compiles the kernel.
7. Render a known fixture on CPU fallback and Metal where supported.
8. Test zero, default, minimum, maximum and invalid parameter values.
9. Test alpha edges, portrait and landscape textures, odd dimensions, cancellation and repeated renders.
10. Test that changing a parameter or effect order changes the cache identity.

For an imported effect, the same validator and compiler are used. Installation is staged and atomic. Metal source is executable code, not inert data. Manifest validation does not sandbox a malicious shader; publisher identity, signing, trust prompts and update policy remain necessary before a public third-party marketplace.

## 9. Reference sources

- [After Effects SDK: Parameters](https://ae-plugins.docsforadobe.dev/effect-basics/parameters/)
- [After Effects SDK: PF_ParamDef](https://ae-plugins.docsforadobe.dev/effect-basics/PF_ParamDef/)
- [After Effects SDK: SmartFX](https://ae-plugins.docsforadobe.dev/smartfx/smartfx/)
- [After Effects SDK: Multi-Frame Rendering](https://ae-plugins.docsforadobe.dev/effect-details/multi-frame-rendering-in-ae/)
- [After Effects SDK: GPU effect build instructions](https://ae-plugins.docsforadobe.dev/intro/gpu-build-instructions/)
- [Alight Motion effect catalogue](https://guide.alightmotion.com/effects/)
- [Alight Motion Brightness / Contrast](https://guide.alightmotion.com/effects/brightness-contrast)
- [Alight Motion Motion Blur](https://guide.alightmotion.com/effects/motion-blur)
- [Alight Motion Soft Glow](https://guide.alightmotion.com/effects/soft-glow)
- [Alight Motion Light Glow](https://guide.alightmotion.com/effects/light-glow)
- [Alight Motion Copy and Paste Effects](https://support.alightmotion.com/hc/en-us/articles/13725250940689-How-do-I-copy-and-paste-effects)
- [Alight Motion Performance Guide](https://support.alightmotion.com/hc/en-us/articles/10537513451793-Performance-Guide)
- [Alight Motion Extract Audio workflow](https://support.alightmotion.com/hc/en-us/articles/13398462602257-How-do-I-extract-audio-from-a-video-layer)
- [Alight Motion custom font import](https://support.alightmotion.com/hc/en-us/articles/10536992041617-How-do-I-import-my-own-fonts)
- [Alight Motion Effects Guide](https://support.alightmotion.com/hc/en-us/articles/10536991943569-Effects-Guide)

## ABI v2 typed parameters

New packages may select `shaderContractVersion: 2` and declare `typedParameters`. Types include float, integer, boolean, angle, color, point, point3D, enumeration, path, layer, group and button. Each entry uses a stable machine key, exact user-facing title, optional numeric bounds, animation policy, interpolation mode and optional group. Enum options use stable IDs and separate display titles. Group and button controls are UI metadata and do not consume GPU records.

Color values use RGBA components; points use two or three coordinates; paths use a separate packed float2 buffer. Boolean, enum and layer values should use hold/step interpolation. Numeric values can use continuous interpolation. Keep v1 packages unchanged. Do not change a released package's contract version without migrating its shader signature and parameter schema.

The ABI v2 buffer uses a 16-byte header followed by up to 64 32-byte aligned parameter records. A separate buffer carries up to 256 path points. The optional render contract declares input padding, output expansion, temporal frame offsets and up to eight layer inputs. Import validation rejects declarations outside these limits. Increment the package version when shader behavior or parameter schema changes.

## Reference research

The public effect taxonomy and current effect names are checked against Adobe's [After Effects effect list](https://helpx.adobe.com/after-effects/desktop/apply-effects-and-animation-presets/effects-and-animation-presets/effect-list.html). The Effect Controls interaction model follows Adobe's documented reset, duplicate, reorder and property-group behavior: [Effects and animation presets](https://helpx.adobe.com/after-effects/desktop/apply-effects-and-animation-presets/effects-and-animation-presets/effects-animation-presets-overview.html).

Community discussions distinguish effect instances from animation presets and describe cross-layer effect dependencies and property-specific animation. See [Effects versus presets](https://community.adobe.com/questions-529/how-do-i-know-what-the-effect-i-have-used-is-called-35921), [referenced layers in effects](https://community.adobe.com/havfw69955/attachments/havfw69955/after-effects-beta/1177/1/CompositionProfiler_Updated_2021_8_16.pdf#page=2), and [effect parameter connections](https://community.adobe.com/questions-529/arbitrary-and-standard-parameter-connection-48173).

A matching label alone does not make an effect a 1:1 recreation. Aether must match the documented property set, units, defaults, supported color depths, rendering semantics and frame dependencies before marking an effect as compatible. Effects with different behavior remain explicitly Aether-specific.


## Native-style discrete controls and Radial Blur

ABI v2 uses typed values for controls that are not continuous numeric sliders:

- `boolean` renders as an on/off switch. The value is stored as a Boolean and packed with type tag 3.
- `enumeration` renders as a menu with stable option IDs and user-facing titles. The selected option is packed as its declared option index with type tag 8.
- Discrete controls default to hold interpolation and should normally set `animatable: false` unless animating the selection is intentional.
- The instance-level enable switch is separate from a Boolean parameter: disabling an instance bypasses the entire effect, while a Boolean parameter controls one behavior inside the effect.

The built-in Radial Blur package follows the documented After Effects property structure: **Amount**, **Center**, **Type** (Spin / Zoom), and **Antialiasing (Best Quality)** (Low / High). Amount uses the documented 0–1000 valid range, Center is a point, and the two menus are discrete controls. The current host stores Center in normalized layer coordinates so it remains stable when preview resolution changes. Low / High select the sampling quality used by Aether's Metal kernel.

The built-in Gaussian Blur package exposes **Blurriness**, **Blur Dimensions** (Horizontal and Vertical / Horizontal / Vertical), and **Repeat Edge Pixels**. The latter is a Boolean switch; the dimensions selector is an enum. The shader reads these values from typed ABI v2 records rather than relying on unvalidated record positions.

Adobe's current Radial Blur reference describes Spin and Zoom behavior and the Best/Draft anti-aliasing quality distinction. Historical Adobe effect-control examples show the exact property labels and the Low / High Antialiasing (Best Quality) choices. See [Adobe's Radial Blur reference](https://helpx.adobe.com/after-effects/desktop/apply-effects-and-animation-presets/list-of-effects/blur-sharpen-effects.html), [the Effect Controls workflow](https://helpx.adobe.com/after-effects/desktop/apply-effects-and-animation-presets/effects-and-animation-presets/effects-animation-presets-overview.html), and [an Adobe Community discussion of checkbox and dropdown controls](https://community.adobe.com/questions-529/how-can-i-make-toggle-switch-with-checkboxes-in-after-effects-47041).


## Glow package parity

The bundled Glow package uses the After Effects **Glow** name and documented controls: Glow Based On, Glow Threshold, Glow Radius, Glow Intensity, Composite Original, Glow Colors, Color A, Color B and Glow Dimensions. The current Metal implementation covers color/alpha thresholding, horizontal/vertical sampling, A/B glow colors and On Top / Behind / None composition. It does not yet reproduce arbitrary color-loop maps or every Glow Operation blend mode; do not label those unimplemented capabilities as complete.

Adobe documents these properties and Composite Original behavior in its [Glow effect reference](https://helpx.adobe.com/after-effects/desktop/apply-effects-and-animation-presets/list-of-effects/stylize-effects.html). The shader remains an Aether implementation and needs pixel-difference validation against Adobe renders before claiming exact render parity.


Glow Threshold uses the After Effects percentage scale (0–100). The v2.0.0 package stored this value normalized from 0–1, so the compositor converts saved v1/v2.0.0 instance values and keyframes to the v2.1.0 percentage scale before packing. New v2.1.0 instances store the native percentage value directly.


### Radial Blur controls

The bundled Radial Blur exposes Amount, Center, Type (Spin or Zoom), and Antialiasing (Best Quality) with Low, Medium and High quality levels. The Metal implementation maps those levels to 8, 16 and 32 radial samples per output pixel. This is Aether's quality mapping; Adobe's effect reference defines the public controls, but does not prescribe these internal sample counts.


## After Effects reference notes

The shipped effects follow the public names and property conventions documented by Adobe. For example, the official [Radial Blur reference](https://helpx.adobe.com/after-effects/desktop/apply-effects-and-animation-presets/list-of-effects/blur-sharpen-effects.html) describes Amount, Center and Type (Spin/Zoom); Spin Amount is measured in degrees, while Zoom Amount controls blur length. It describes Draft/Best quality behavior rather than three native quality levels. Aether's Low/Medium/High Antialiasing selector is therefore an intentional Aether extension, not an Adobe-identical property.

The official [Glow reference](https://helpx.adobe.com/after-effects/desktop/apply-effects-and-animation-presets/list-of-effects/stylize-effects.html) lists Glow Based On, Glow Threshold, Glow Radius, Glow Intensity, Composite Original, Glow Operation, Glow Colors, Color Looping, Color Loops, Color Phase, A & B Midpoint, Color A, Color B and Glow Dimensions. The current package implements only a subset. Missing controls and render behavior must remain tracked as incomplete rather than being represented as full Glow parity.

The [Hue/Saturation reference](https://helpx.adobe.com/archive/en/after-effects/cc/2015/after_effects_reference.pdf) documents Channel Control, Channel Range, Master Hue, Master Saturation, Master Lightness and Colorize controls. The current implementation has the Master and Colorize groups but not per-color channel ranges; full parity remains incomplete.


The Glow package now includes a native Glow Operation menu for Add, Screen, Color Dodge, Lighten, Multiply, Overlay, Soft Light and Hard Light. The shader implements these blend modes when Composite Original is On Top. Behind composites the glow behind the source, and None emits the glow-only result. This is a supported subset of Adobe's broader Glow Operation choices; Silhouette Alpha, arbitrary maps, full Color Looping, Color Loops, Color Phase and A & B Midpoint are not implemented yet.

Glow Radius maps to the spatial sample radius in pixels. The current fixed 5×5 kernel samples at offsets spanning approximately the requested radius; larger radii remain a performance/quality trade-off and should be replaced with a separable or multi-pass blur before production-grade large-radius parity.


Invert now exposes the full documented Channel groups: RGB/Red/Green/Blue, HLS/Hue/Lightness/Saturation, YIQ/Luminance/In Phase Chrominance/Quadrature Chrominance, and Alpha. Blend With Original follows Adobe's transparency semantics: 0% applies the full effect and 100% leaves the original unchanged. The package is version 2.2.0 and converts saved 2.1.0 values from the previous scale during rendering.


Hue/Saturation now includes a Channel Control dropdown for Master and the six color ranges. Each selection exposes its own Hue, Saturation and Lightness controls; the Colorize toggle reveals Colorize Hue/Saturation/Lightness. The channel ranges currently use a fixed 30-degree core with 30-degree feather on each side. Adobe's Channel Range graph remains a separate feature and is not yet editable.


## ABI v2 region, temporal and layer inputs

Use the extended render context only when a package needs a declared input region, output expansion, temporal frame dependencies or referenced-layer inputs. The host plans bounds before dispatch and binds auxiliary textures; do not make shaders infer dependencies from texture dimensions.

- Set `inputPadding` to the maximum sample radius/offset required by all valid parameter values.
- Set `outputExpansion` when the effect can generate pixels outside the requested input bounds.
- Declare non-zero temporal offsets in `temporalFrameOffsets`; the host provides sorted, cached frames at those offsets.
- Declare each `.layer` parameter in `layerInputs`; use a UUID value and never hash the UUID into a float parameter.
- Check `renderContext.counts` before reading an optional layer or temporal texture.
- Use `renderContext.temporalOffsets` to map a temporal offset to its texture-array index.
- Use global coordinates from `outputRegion` and `sourceExtent` for spatially stable effects; use `inputRegion` to translate to the cropped input texture.
- Return an error for a required input that cannot be resolved. Never silently substitute the current layer or a raw source frame.

Legacy ABI v2 kernels remain supported when they do not declare these dependencies. New render-contract declarations require the extended kernel signature.

## Research gate for new built-in effects

Aether's effect catalogue follows a research-before-build rule: verify the actual control model in current documentation and decode a real preset before creating a package manifest. The decoded samples currently available include ADBE Sharpen, BCC Unsharp Mask, Sapphire Sharpen, Hue/Saturation, Sapphire Glow/Vignette, Sapphire BlurMoCurves and Twixtor Pro. They do not provide direct preset evidence for Curves, Levels, Color Balance, Tritone, Bilateral Blur, Directional Blur, Displacement Map, Turbulent/Fractal Noise, Mesh Warp, Find Edges, Mosaic, Posterize, Cartoon, Echo, Time Displacement or Posterize Time.

The current branch now includes independent packages for Sharpen, Exposure, Tint, Tritone, Color Balance and Curves. Their public labels and known limitations are recorded in `docs/after-effects-50-effect-reference.md`. Do not invent undocumented defaults, ranges, enum labels or color values for the remaining effects; add each package only after the matching effect documentation and reference evidence have been recorded in `docs/research.md`.
