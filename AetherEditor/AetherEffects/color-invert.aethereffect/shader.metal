#include <metal_stdlib>
using namespace metal;
kernel void aether_main(texture2d<half, access::read> inputTexture [[texture(0)]], texture2d<half, access::write> outputTexture [[texture(1)]], constant float *parameters [[buffer(0)]], uint2 position [[thread_position_in_grid]]) {
    if (position.x >= outputTexture.get_width() || position.y >= outputTexture.get_height()) return;
    const float4 source = float4(inputTexture.read(position));
    const float3 inverted = max(float3(source.a) - source.rgb, float3(0.0));
    outputTexture.write(half4(half3(inverted), half(source.a)), position);
}
