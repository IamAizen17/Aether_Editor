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
    const uint width = inputTexture.get_width();
    const uint height = inputTexture.get_height();
    const float radius = clamp(parameters->records[0].value.x, 0.0, 80.0);
    const float stepSize = radius * 0.125;
    const float sigma = max(radius * 0.25, 0.5);
    float4 total = float4(0.0);
    float weightTotal = 0.0;
    for (int y = -2; y <= 2; ++y) {
        for (int x = -2; x <= 2; ++x) {
            const int2 offset = int2(round(float2(float(x), float(y)) * stepSize));
            const int2 samplePosition = clamp(int2(position) + offset, int2(0), int2(int(width) - 1, int(height) - 1));
            const float distanceSquared = float(x * x + y * y);
            const float weight = exp(-distanceSquared / (2.0 * sigma * sigma));
            total += float4(inputTexture.read(uint2(samplePosition))) * weight;
            weightTotal += weight;
        }
    }
    outputTexture.write(half4(total / max(weightTotal, 0.0001)), position);
}
