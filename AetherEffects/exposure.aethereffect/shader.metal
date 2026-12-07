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

inline float3 srgbToLinear(float3 value) {
    const float3 low = value / 12.92;
    const float3 high = pow((value + 0.055) / 1.055, float3(2.4));
    return select(high, low, value <= float3(0.04045));
}

inline float3 linearToSRGB(float3 value) {
    const float3 safeValue = max(value, float3(0.0));
    const float3 low = safeValue * 12.92;
    const float3 high = 1.055 * pow(safeValue, float3(1.0 / 2.4)) - 0.055;
    return select(high, low, safeValue <= float3(0.0031308));
}

inline float applyExposureChannel(float value, float exposure, float offset, float gamma) {
    const float exposed = value * exp2(exposure);
    const float offsetValue = exposed + offset;
    const float gammaValue = max(abs(gamma), 0.1);
    return sign(offsetValue) * pow(abs(offsetValue), 1.0 / gammaValue);
}

kernel void aether_main(
    texture2d<half, access::read> inputTexture [[texture(0)]],
    texture2d<half, access::write> outputTexture [[texture(1)]],
    constant AetherEffectParameterBufferV2 *parameters [[buffer(0)]],
    uint2 position [[thread_position_in_grid]]
) {
    if (position.x >= outputTexture.get_width() || position.y >= outputTexture.get_height()) return;

    const half4 source = inputTexture.read(position);
    const float alpha = clamp(float(source.a), 0.0, 1.0);
    if (alpha <= 0.0001) {
        outputTexture.write(half4(0.0h), position);
        return;
    }

    float3 rgb = clamp(float3(source.rgb) / alpha, 0.0, 1.0);
    const uint channelMode = uint(max(parameters->records[0].value.x, 0.0));
    const bool bypassLinearLight = parameters->records[13].value.x >= 0.5;

    if (!bypassLinearLight) rgb = srgbToLinear(rgb);

    if (channelMode == 0) {
        rgb.r = applyExposureChannel(
            rgb.r,
            parameters->records[1].value.x,
            parameters->records[2].value.x,
            parameters->records[3].value.x
        );
        rgb.g = applyExposureChannel(
            rgb.g,
            parameters->records[1].value.x,
            parameters->records[2].value.x,
            parameters->records[3].value.x
        );
        rgb.b = applyExposureChannel(
            rgb.b,
            parameters->records[1].value.x,
            parameters->records[2].value.x,
            parameters->records[3].value.x
        );
    } else {
        rgb.r = applyExposureChannel(
            rgb.r,
            parameters->records[4].value.x,
            parameters->records[5].value.x,
            parameters->records[6].value.x
        );
        rgb.g = applyExposureChannel(
            rgb.g,
            parameters->records[7].value.x,
            parameters->records[8].value.x,
            parameters->records[9].value.x
        );
        rgb.b = applyExposureChannel(
            rgb.b,
            parameters->records[10].value.x,
            parameters->records[11].value.x,
            parameters->records[12].value.x
        );
    }

    if (!bypassLinearLight) rgb = linearToSRGB(rgb);
    rgb = clamp(rgb, 0.0, 1.0);
    outputTexture.write(half4(half3(rgb * alpha), half(alpha)), position);
}
