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

kernel void aether_main(texture2d<half, access::read> inputTexture [[texture(0)]], texture2d<half, access::write> outputTexture [[texture(1)]], constant AetherEffectParameterBufferV2 *parameters [[buffer(0)]],
    device const float2 *pathPoints [[buffer(1)]], uint2 position [[thread_position_in_grid]]) {
    if (position.x >= outputTexture.get_width() || position.y >= outputTexture.get_height()) return;
    const float4 source = float4(inputTexture.read(position));
    const float intensity = clamp(parameters->records[0].value.x, 0.0, 2.0);
    const float radius = clamp(parameters->records[1].value.x, 0.0, 3.0);
    const float2 size = float2(float(inputTexture.get_width()), float(inputTexture.get_height()));
    const float2 uv = (float2(position) + 0.5) / max(size, float2(1.0));
    const float distanceFromCenter = length((uv - 0.5) * 2.0);
    const float edge = smoothstep(max(radius * 0.35, 0.001), max(radius, 0.002), distanceFromCenter);
    const float factor = clamp(1.0 - intensity * edge, 0.0, 1.0);
    outputTexture.write(half4(half3(source.rgb * factor), half(source.a)), position);
}
