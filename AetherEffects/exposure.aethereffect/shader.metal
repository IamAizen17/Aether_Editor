#include <metal_stdlib>
using namespace metal;

struct AetherEffectParameterRecordV2 {
    uint keyHash;
    uint typeTag;
    uint flags;
    uint payloadOffset;
    float4 value;
};
struct AetherEffectParameterBufferV2 {
    uint magic;
    uint version;
    uint recordCount;
    uint pathPointCount;
    AetherEffectParameterRecordV2 records[64];
};

// Record order matches effects.json "typedParameters": 0 = exposure (stops),
// 1 = offset, 2 = gammaCorrection
//
// Note: After Effects documents that Exposure performs its calculations in
// linear color space. The exact sRGB<->linear transform AE uses internally
// isn't publicly documented in exact form, so this uses the standard
// pow(2.2)/pow(1/2.2) approximation rather than a precise sRGB EOTF. Treat
// the visual result as a close approximation, not a pixel-exact match.
kernel void aether_main(
    texture2d<half, access::read> inputTexture [[texture(0)]],
    texture2d<half, access::write> outputTexture [[texture(1)]],
    constant AetherEffectParameterBufferV2 *parameters [[buffer(0)]],
    device const float2 *pathPoints [[buffer(1)]],
    uint2 position [[thread_position_in_grid]]
) {
    if (position.x >= outputTexture.get_width() || position.y >= outputTexture.get_height()) return;

    const float4 source = float4(inputTexture.read(position));
    const float alpha = clamp(source.a, 0.0, 1.0);
    const float3 straight = alpha > 0.0001 ? source.rgb / alpha : float3(0.0);

    const float exposureStops = clamp(parameters->records[0].value.x, -10.0, 10.0);
    const float offsetValue = clamp(parameters->records[1].value.x, -1.0, 1.0);
    const float gammaCorrection = max(parameters->records[2].value.x, 0.01);

    const float3 linear = pow(max(straight, 0.0), float3(2.2));
    const float3 exposed = linear * pow(2.0, exposureStops) + offsetValue;
    const float3 gammaApplied = sign(exposed) * pow(abs(max(exposed, 0.0)), float3(1.0 / gammaCorrection));
    const float3 result = pow(max(gammaApplied, 0.0), float3(1.0 / 2.2));

    outputTexture.write(half4(half3(clamp(result, 0.0, 1.0) * alpha), half(alpha)), position);
}
