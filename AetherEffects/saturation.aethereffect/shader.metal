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
    const float saturation = clamp(parameters->records[0].value.x, 0.0, 2.0);
    const float luminance = dot(source.rgb, float3(0.2126, 0.7152, 0.0722));
    const float3 result = mix(float3(luminance), source.rgb, saturation);
    outputTexture.write(half4(half3(max(result, float3(0.0))), half(source.a)), position);
}
