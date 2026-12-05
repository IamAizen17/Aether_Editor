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

float hueChannel(float p, float q, float t) {
    if (t < 0.0) t += 1.0;
    if (t > 1.0) t -= 1.0;
    if (t < 1.0 / 6.0) return p + (q - p) * 6.0 * t;
    if (t < 1.0 / 2.0) return q;
    if (t < 2.0 / 3.0) return p + (q - p) * (2.0 / 3.0 - t) * 6.0;
    return p;
}
float3 rgbToHsl(float3 color) {
    float maximum = max(color.r, max(color.g, color.b));
    float minimum = min(color.r, min(color.g, color.b));
    float lightness = (maximum + minimum) * 0.5;
    if (maximum - minimum < 0.00001) return float3(0.0, 0.0, lightness);
    float delta = maximum - minimum;
    float saturation = lightness > 0.5 ? delta / (2.0 - maximum - minimum) : delta / (maximum + minimum);
    float hue;
    if (maximum == color.r) hue = (color.g - color.b) / delta + (color.g < color.b ? 6.0 : 0.0);
    else if (maximum == color.g) hue = (color.b - color.r) / delta + 2.0;
    else hue = (color.r - color.g) / delta + 4.0;
    return float3(hue / 6.0, saturation, lightness);
}
float3 hslToRgb(float3 hsl) {
    float h = fract(hsl.x);
    float sat = clamp(hsl.y, 0.0, 1.0);
    float light = clamp(hsl.z, 0.0, 1.0);
    if (sat < 0.00001) return float3(light);
    float q = light < 0.5 ? light * (1.0 + sat) : light + sat - light * sat;
    float p = 2.0 * light - q;
    return float3(hueChannel(p, q, h + 1.0 / 3.0), hueChannel(p, q, h), hueChannel(p, q, h - 1.0 / 3.0));
}
float3 rgbToYiq(float3 c) {
    return float3(dot(c, float3(0.299, 0.587, 0.114)),
                  dot(c, float3(0.596, -0.274, -0.322)),
                  dot(c, float3(0.211, -0.523, 0.312)));
}
float3 yiqToRgb(float3 c) {
    return float3(c.x + 0.956 * c.y + 0.621 * c.z,
                  c.x - 0.272 * c.y - 0.647 * c.z,
                  c.x - 1.106 * c.y + 1.703 * c.z);
}

kernel void aether_main(
    texture2d<half, access::read> inputTexture [[texture(0)]],
    texture2d<half, access::write> outputTexture [[texture(1)]],
    constant AetherEffectParameterBufferV2 *parameters [[buffer(0)]],
    device const float2 *pathPoints [[buffer(1)]],
    uint2 position [[thread_position_in_grid]]
) {
    if (position.x >= outputTexture.get_width() || position.y >= outputTexture.get_height()) return;

    const float4 source = float4(inputTexture.read(position));
    const uint channel = uint(max(parameters->records[0].value.x, 0.0) + 0.5);
    const float blend = clamp(parameters->records[1].value.x / 100.0, 0.0, 1.0);
    const float3 straight = source.a > 0.00001 ? source.rgb / source.a : float3(0.0);
    float3 processed = straight;
    float alpha = source.a;

    if (channel <= 3) {
        if (channel == 0 || channel == 1) processed.r = 1.0 - processed.r;
        if (channel == 0 || channel == 2) processed.g = 1.0 - processed.g;
        if (channel == 0 || channel == 3) processed.b = 1.0 - processed.b;
    } else if (channel >= 4 && channel <= 7) {
        float3 hsl = rgbToHsl(clamp(straight, 0.0, 1.0));
        if (channel == 4 || channel == 5) hsl.x = 1.0 - hsl.x;
        if (channel == 4 || channel == 6) hsl.z = 1.0 - hsl.z;
        if (channel == 4 || channel == 7) hsl.y = 1.0 - hsl.y;
        processed = hslToRgb(hsl);
    } else if (channel >= 8 && channel <= 11) {
        float3 yiq = rgbToYiq(straight);
        if (channel == 8 || channel == 9) yiq.x = 1.0 - yiq.x;
        if (channel == 8 || channel == 10) yiq.y = -yiq.y;
        if (channel == 8 || channel == 11) yiq.z = -yiq.z;
        processed = yiqToRgb(yiq);
    } else if (channel == 12) {
        alpha = 1.0 - alpha;
    }

    const float3 blended = mix(straight, processed, 1.0 - blend);
    const float outputAlpha = mix(source.a, alpha, 1.0 - blend);
    outputTexture.write(half4(half3(blended * outputAlpha), half(outputAlpha)), position);
}
