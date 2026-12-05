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

    const uint width = inputTexture.get_width();
    const uint height = inputTexture.get_height();
    const float amount = clamp(parameters->records[0].value.x, 0.0, 1000.0);
    const float2 normalizedCenter = clamp(parameters->records[1].value.xy, float2(0.0), float2(1.0));
    const float2 center = normalizedCenter * (float2(float(width), float(height)) - 1.0);
    const uint blurType = uint(max(parameters->records[2].value.x, 0.0) + 0.5);
    const uint antialiasing = uint(max(parameters->records[3].value.x, 0.0) + 0.5);
    const uint sampleCount = antialiasing == 2 ? 32 : (antialiasing == 1 ? 16 : 8);
    const float2 origin = float2(position);
    const float2 radial = origin - center;
    float4 accumulated = float4(0.0);
    const int2 maximum = int2(int(width) - 1, int(height) - 1);

    for (uint index = 0; index < sampleCount; ++index) {
        const float progress = sampleCount > 1 ? float(index) / float(sampleCount - 1) : 0.0;
        float2 samplePosition = origin;
        if (blurType == 0) {
            const float angle = amount * progress * 0.017453292519943295;
            const float cosine = cos(angle);
            const float sine = sin(angle);
            const float2 rotated = float2(
                radial.x * cosine - radial.y * sine,
                radial.x * sine + radial.y * cosine
            );
            samplePosition = center + rotated;
        } else {
            samplePosition = origin + (center - origin) * (progress * amount / 1000.0);
        }
        const int2 bounded = clamp(int2(round(samplePosition)), int2(0), maximum);
        accumulated += float4(inputTexture.read(uint2(bounded)));
    }

    const float4 result = accumulated / float(sampleCount);
    outputTexture.write(half4(half3(result.rgb), half(result.a)), position);
}
