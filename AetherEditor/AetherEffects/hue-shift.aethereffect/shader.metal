#include <metal_stdlib>
using namespace metal;
kernel void aether_main(texture2d<half, access::read> inputTexture [[texture(0)]], texture2d<half, access::write> outputTexture [[texture(1)]], constant float *parameters [[buffer(0)]], uint2 position [[thread_position_in_grid]]) {
    if (position.x >= outputTexture.get_width() || position.y >= outputTexture.get_height()) return;
    const float4 source = float4(inputTexture.read(position));
    const float angle = clamp(parameters[0], -180.0, 180.0) * M_PI_F / 180.0;
    const float3 axis = normalize(float3(1.0, 1.0, 1.0));
    const float cosine = cos(angle);
    const float sine = sin(angle);
    const float3 rotated = source.rgb * cosine + cross(axis, source.rgb) * sine + axis * dot(axis, source.rgb) * (1.0 - cosine);
    outputTexture.write(half4(half3(max(rotated, float3(0.0))), half(source.a)), position);
}
