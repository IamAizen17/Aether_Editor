# Aether Effect Package Format

The first package schema is a directory-based document package with the `.aethereffect` extension. It is deliberately kept independent from project manifests and timeline effect instances.

## Package contents

```text
Glow.aethereffect/
  effects.json
  shader.metal
  preview.png
```

- `effects.json` is required metadata.
- `shader.metal` is the Metal Shading Language implementation.
- `preview.png` is an optional library thumbnail.
- Nested directories, symbolic links and undeclared files are rejected.

The current implementation treats `.aethereffect` as a directory package, not a ZIP archive. A single-file archive transport can be added separately without changing the manifest schema.

## Manifest schema 1

```json
{
  "schemaVersion": 1,
  "id": "com.toxxic.glow",
  "name": "Glow",
  "category": "Stylize",
  "version": "1.0.0",
  "description": "Soft highlight bloom.",
  "entryPoint": "aether_main",
  "shaderFile": "shader.metal",
  "previewFile": "preview.png",
  "parameters": [
    {
      "key": "intensity",
      "title": "Intensity",
      "defaultValue": 0.5,
      "minimum": 0.0,
      "maximum": 2.0,
      "step": 0.01,
      "unit": null
    }
  ]
}
```

All parameter values are finite scalar numbers. Keys are unique identifiers. The current schema supports up to 32 parameters. Parameter order in the manifest is the stable order used when constructing the shader parameter buffer.

## Shader contract

The shader must compile as Metal source and expose a kernel function named `aether_main`. The renderer will supply a source texture, destination texture and a packed parameter buffer in a later integration step. A package is not considered renderable merely because its metadata validates or its source compiles.

## Validation and limits

- Metadata: 64 KB maximum.
- Metal source: 1 MB maximum.
- Preview image: 4 MB maximum.
- Package ID: lowercase letters, digits, dots and hyphens.
- Package names: 80 characters maximum.
- Category: 48 characters maximum.
- Description: 500 characters maximum.
- Parameter count: 32 maximum.
- Only the declared files at the package root are accepted.
- The Metal entry point is fixed to `aether_main`.

Packages are compiled before installation. Installation stages a copy and swaps it into the app-managed Effects directory, restoring the previous package if the replacement move fails. Compiled Metal objects are currently process-memory objects and are rebuilt from source when packages are loaded in a later app session.
