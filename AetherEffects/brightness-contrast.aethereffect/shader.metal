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
    const float brightness = clamp(parameters->records[0].value.x, -1.0, 1.0);
    const float contrast = clamp(parameters->records[1].value.x, 0.0, 3.0);
    const float3 straight = source.a > 0.00001 ? source.rgb / source.a : float3(0.0);
    const float3 adjusted = clamp((straight - 0.5) * contrast + 0.5 + brightness, 0.0, 1.0);
    outputTexture.write(half4(half3(adjusted * source.a), half(source.a)), position);
}
