#include <metal_stdlib>
using namespace metal;
kernel void aether_main(texture2d<half, access::read> inputTexture [[texture(0)]], texture2d<half, access::write> outputTexture [[texture(1)]], constant float *parameters [[buffer(0)]], uint2 position [[thread_position_in_grid]]) {
    if (position.x >= outputTexture.get_width() || position.y >= outputTexture.get_height()) return;
    const uint width = inputTexture.get_width();
    const uint height = inputTexture.get_height();
    const float amount = clamp(parameters[0] / 100.0, 0.0, 1.0);
    const float2 center = (float2(float(width), float(height)) - 1.0) * 0.5;
    const float2 origin = float2(position);
    const float2 direction = center - origin;
    float4 total = float4(0.0);
    constexpr uint sampleCount = 16;
    for (uint index = 0; index < sampleCount; ++index) {
        const float progress = float(index) / float(sampleCount - 1);
        const float2 samplePosition = origin + direction * (progress * amount);
        const int2 roundedPosition = int2(round(samplePosition));
        const int2 boundedPosition = clamp(roundedPosition, int2(0), int2(int(width) - 1, int(height) - 1));
        total += float4(inputTexture.read(uint2(boundedPosition)));
    }
    outputTexture.write(half4(total / float(sampleCount)), position);
}
