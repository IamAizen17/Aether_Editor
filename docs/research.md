# Research: After Effects FFX, AEP, Parsing, and Conversion

This is the central research log for Aether's After Effects interchange work. Add sample-specific observations, format discoveries, parser behavior, conversion mappings, test results, and open questions here. Preserve evidence and distinguish observation from inference.

## 1. Research objectives

Aether aims to understand and selectively convert After Effects preset and project data into its own editable composition and effect model.

Research areas:
- FFX preset container structure and variants.
- Binary record boundaries, byte order, field types, and version differences.
- Effect/property identification and value decoding.
- Keyframe timing, values, interpolation, spatial data, and temporal metadata.
- AEP project container and internal structure.
- Relationship between presets, effects, compositions, footage, plugins, and external dependencies.
- Conversion into a stable Aether intermediate representation.
- Renderability and approximation of converted effects.
- Round-trip fidelity, unsupported-feature reporting, and compatibility testing.

## 2. Evidence rules

For every sample:
- Record the original filename, source/provenance, acquisition date, and cryptographic hash.
- Preserve the original bytes; never edit the only copy.
- Record parser version/commit and exact command or test used.
- Separate raw observations, decoded values, semantic interpretations, and hypotheses.
- Record offsets, lengths, byte order, record identifiers, and confidence when applicable.
- Keep a regression fixture for each confirmed format behavior when redistribution is permitted.
- Do not publish copyrighted presets, project files, footage, fonts, or other bundled assets.

Never generalize one sample's layout to all versions or all files without corroborating samples.

## 3. FFX: current working observations

Prior parser work in this project context identified RIFF/RIFX-style container handling and a FaFx-related form as useful areas to inspect. Big-endian handling was part of that investigation. Treat these as working observations to verify against each actual sample, not a complete public format specification.

For every FFX sample, determine:
- Whether the file begins with a recognized container signature.
- Whether declared container sizes match the actual file length.
- Whether nested chunks/records exist and how their boundaries are encoded.
- Whether byte order is big-endian, little-endian, or varies by field/container.
- Whether the file contains version or class identifiers.
- How property names/identifiers map to effect parameters.
- How static values differ from animated properties.
- How keyframe times and values are represented.
- Whether interpolation, temporal handles, spatial handles, or roving metadata are present.
- Which records are unknown, duplicated, optional, or version-specific.

Do not hard-code assumptions about record order, fixed offsets, or a single FFX variant without fixture evidence.

## 4. Keyframe and property decoding

For each animated property, preserve as much source information as possible:

- Property identity and hierarchy.
- Value type and dimensionality.
- Static/default value.
- Keyframe time and timebase.
- Keyframe value.
- Incoming/outgoing interpolation type.
- Temporal ease/handle information.
- Spatial tangents and continuity/auto-Bezier flags where present.
- Hold/discrete behavior.
- Units, coordinate space, and color space where known.
- Unknown metadata and original raw representation.

The parser should not convert an unknown value into a guessed unit or silently discard metadata. Preserve raw fields and report incomplete interpretation.

## 5. AEP project research

AEP is a project format and must be investigated independently from FFX preset parsing. Do not assume an AEP file is a RIFF container, a sequence of FFX records, or safely decodable using the preset parser.

Research questions:
- What container, compression, and version markers are present?
- Are there nested binary structures or serialized object graphs?
- How are compositions, layers, footage references, effects, and keyframes represented?
- How are plugins, expressions, fonts, color settings, and external assets referenced?
- What project data is portable versus environment-dependent?
- How do versions affect compatibility?
- Can metadata be inspected without reconstructing the complete project?
- Which structures can be converted safely, and which require a native After Effects environment?

Only claim support for structures confirmed by repeatable tests. Preserve unknown blocks and external dependency references when feasible.

## 6. Intermediate representation

Do not map source bytes directly into renderer-specific code. Define a versioned Aether intermediate representation (IR) between parsing and rendering.

Potential IR entities:
- Project and composition metadata.
- Layer hierarchy and ordering.
- Source asset references.
- Typed properties and values.
- Transform data and coordinate spaces.
- Keyframes and interpolation metadata.
- Effect instances and parameter schemas.
- Masks, shapes, text, audio, and camera data.
- External dependencies and plugin identifiers.
- Unsupported-feature diagnostics and source provenance.

The IR must represent unsupported or partially understood source data without pretending it is editable or renderable.

## 7. Conversion pipeline

Recommended logical stages:

1. **Input validation:** size limits, file signature, safe path handling, and malformed-input rejection.
2. **Container parsing:** decode byte-level structure and preserve raw records.
3. **Semantic decoding:** identify properties, effects, values, and animation metadata.
4. **Normalization:** convert known data into typed, unit-aware IR fields.
5. **Capability analysis:** classify each feature as supported, partial, approximated, unsupported, or unknown.
6. **Aether mapping:** map supported IR features to native project/effect models.
7. **Effect resolution:** resolve effect implementations and dependencies.
8. **Preview/render:** evaluate the mapped composition using Aether's renderer.
9. **Diagnostics:** report dropped, approximated, unresolved, and preserved data.
10. **Serialization:** write Aether project data with a versioned schema.

Parsing success is not conversion success. Conversion success is not rendering parity.

## 8. Effect implementation and rendering

A parsed After Effects effect does not automatically have an equivalent GLSL implementation.

For each effect, document:
- Source effect identity and version.
- Parameter schema, defaults, units, ranges, and animation support.
- Input/output assumptions.
- Color-space and alpha behavior.
- Time dependency and frame-history requirements.
- CPU/GPU implementation availability.
- Pass count, intermediate formats, precision, and memory requirements.
- Known differences from the source application.
- Test images and numerical/visual comparison method.

Keep effect metadata, evaluation, and rendering implementation separate. A multipass shader graph may be suitable for some effects, while others require temporal buffers, CPU processing, external dependencies, or cannot be reproduced faithfully.

## 9. Validation strategy

- Maintain a fixture corpus with hashes and provenance.
- Test valid files, truncated files, corrupt sizes, unknown chunks, duplicate records, and oversized inputs.
- Test endianness and version differences explicitly.
- Test static and animated values.
- Test keyframe timing, interpolation, and spatial metadata.
- Test parser determinism and resource limits.
- Test round-trip behavior for formats Aether writes itself.
- Compare converted results against known reference output where legally and technically possible.
- Record visual differences and unsupported features; do not describe approximations as exact parity.

## 10. Research log template

For each investigation, add:

### [Date] Short finding title

- **Question:**
- **Samples:** filenames and hashes.
- **Method:** tool, parser version, and exact test.
- **Observation:** directly measured facts.
- **Interpretation:** semantic meaning and confidence.
- **Alternatives:** other plausible explanations.
- **Result:** confirmed, partial, rejected, or inconclusive.
- **Regression coverage:** fixture/test identifiers.
- **Open questions:**
- **Next action:**

## 11. Open questions

- Which FFX signatures and variants are confirmed by the current sample corpus?
- Which property types and effect identifiers have stable mappings?
- Which keyframe interpolation variants have been decoded and tested?
- What is the actual AEP container structure across supported versions?
- Which AEP data can be inspected without a complete project decoder?
- What IR schema best represents partial conversion and source provenance?
- Which effects can be implemented with acceptable visual fidelity?
- What external dependencies must be reported or resolved?
- What legal and licensing constraints apply to test fixtures and compatibility work?

## 12. Support claims

Publish a compatibility statement only when backed by fixtures and tests. Use explicit categories:
- Parsed: structure was decoded.
- Interpreted: semantic meaning is understood.
- Converted: mapped into Aether's project model.
- Editable: represented by functional Aether controls.
- Renderable: Aether can produce output for the feature.
- Validated: output has been tested against a defined reference.

Do not use a single vague label such as "FFX supported" or "AEP supported" when support differs by feature or version.
