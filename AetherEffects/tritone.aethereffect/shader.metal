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

// Record order matches effects.json "typedParameters": 0 = shadows (color),
// 1 = midtones (color), 2 = highlights (color), 3 = blendWithOriginal (0..100 %)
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

    const float3 shadows = parameters->records[0].value.rgb;
    const float3 midtones = parameters->records[1].value.rgb;
    const float3 highlights = parameters->records[2].value.rgb;
    const float blend = clamp(parameters->records[3].value.x, 0.0, 100.0) / 100.0;

    const float luminance = clamp(dot(straight, float3(0.2126, 0.7152, 0.0722)), 0.0, 1.0);
    float3 mapped;
    if (luminance < 0.5) {
        mapped = mix(shadows, midtones, luminance * 2.0);
    } else {
        mapped = mix(midtones, highlights, (luminance - 0.5) * 2.0);
    }
    const float3 result = mix(straight, mapped, blend);

    outputTexture.write(half4(half3(clamp(result, 0.0, 1.0) * alpha), half(alpha)), position);
}
