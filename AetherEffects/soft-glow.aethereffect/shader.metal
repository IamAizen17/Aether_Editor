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
    if (position.x >= outputTexture.get_width() || position.y >= outputTexture.get_height()) {
        return;
    }

    const uint width = inputTexture.get_width();
    const uint height = inputTexture.get_height();
    const float intensity = clamp(parameters->records[0].value.x, 0.0, 3.0);
    const float threshold = clamp(parameters->records[1].value.x, 0.0, 1.0);
    const float4 source = float4(inputTexture.read(position));

    float3 bloom = float3(0.0);
    float weightTotal = 0.0;
    for (int y = -2; y <= 2; ++y) {
        for (int x = -2; x <= 2; ++x) {
            int2 samplePosition = int2(position) + int2(x, y);
            samplePosition = clamp(samplePosition, int2(0), int2(int(width) - 1, int(height) - 1));
            const float4 sampleColor = float4(inputTexture.read(uint2(samplePosition)));
            const float luminance = dot(sampleColor.rgb, float3(0.2126, 0.7152, 0.0722));
            const float highlight = max(luminance - threshold, 0.0);
            const float weight = (x == 0 && y == 0) ? 4.0 : ((abs(x) + abs(y) == 1) ? 2.0 : 1.0);
            bloom += max(sampleColor.rgb - threshold, float3(0.0)) * weight * step(0.0001, highlight);
            weightTotal += weight;
        }
    }

    bloom /= max(weightTotal, 1.0);
    const float3 result = max(source.rgb + bloom * intensity, float3(0.0));
    outputTexture.write(half4(half3(result), half(source.a)), position);
}
