undefined
## Reference research

The public effect taxonomy and current effect names are checked against Adobe's [After Effects effect list](https://helpx.adobe.com/after-effects/desktop/apply-effects-and-animation-presets/effects-and-animation-presets/effect-list.html). The shipped category labels follow that list, including Blur & Sharpen, Channel, Color Correction, Distort, Generate, Keying, Matte, Noise & Grain, Perspective, Simulation, Stylize, Text, Time, Transition and Utility, plus the application-specific Audio, 3D Channel, Immersive Video, Boris FX Mocha and CINEMA 4D groups.

The Effect Controls interaction model is based on documented Adobe behavior: effects can be reset, duplicated, reordered in the render stack, and their property groups expanded or collapsed. See [Effects and animation presets](https://helpx.adobe.com/after-effects/desktop/apply-effects-and-animation-presets/effects-and-animation-presets/effects-animation-presets-overview.html).

Community discussions clarify that effect instances are separate from animation presets, that effects referenced by other effects may cause dependent layers to render, and that effect property animation is independent per property. See [Effects versus presets](https://community.adobe.com/questions-529/how-do-i-know-what-the-effect-i-have-used-is-called-35921), [referenced layers in effects](https://community.adobe.com/havfw69955/attachments/havfw69955/after-effects-beta/1177/1/CompositionProfiler_Updated_2021_8_16.pdf#page=2), and [parameter connections](https://community.adobe.com/questions-529/arbitrary-and-standard-parameter-connection-48173).

A matching label alone does not make an effect a 1:1 recreation. Aether must match the documented property set, units, defaults, supported color depths, rendering semantics and frame dependencies before marking an effect as compatible. Effects with different behavior remain explicitly Aether-specific.
