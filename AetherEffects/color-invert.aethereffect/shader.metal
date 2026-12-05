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

kernel void aether_main(
    texture2d<half, access::read> inputTexture [[texture(0)]],
    texture2d<half, access::write> outputTexture [[texture(1)]],
    constant AetherEffectParameterBufferV2 *parameters [[buffer(0)]],
    device const float2 *pathPoints [[buffer(1)]],
    uint2 position [[thread_position_in_grid]]
) {
    if (position.x >= outputTexture.get_width() || position.y >= outputTexture.get_height()) return;
    float4 source = float4(inputTexture.read(position));
    float4 inverted = source;
    uint channel = uint(max(parameters->records[0].value.x, 0.0) + 0.5);

    if (channel == 0) inverted.rgb = 1.0 - source.rgb;
    else if (channel == 1) inverted.r = 1.0 - source.r;
    else if (channel == 2) inverted.g = 1.0 - source.g;
    else if (channel == 3) inverted.b = 1.0 - source.b;
    else if (channel == 4) inverted.a = 1.0 - source.a;

    float blend = clamp(parameters->records[1].value.x / 100.0, 0.0, 1.0);
    float4 result = mix(source, inverted, blend);
    outputTexture.write(half4(half3(result.rgb), half(result.a)), position);
}
