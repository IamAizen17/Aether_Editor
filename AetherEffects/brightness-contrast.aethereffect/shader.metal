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

struct AetherEffectRenderContextV2 {
    int4 inputRegion;
    int4 outputRegion;
    int4 sourceExtent;
    uint4 counts;
    int4 temporalOffsets[9];
};

inline uint2 aetherInputPosition(
    uint2 outputPosition,
    texture2d<half, access::read> inputTexture,
    constant AetherEffectRenderContextV2 *renderContext
) {
    const int2 globalPosition = int2(outputPosition) + renderContext->outputRegion.xy;
    const int2 localPosition = globalPosition - renderContext->inputRegion.xy;
    const int2 maximum = int2(inputTexture.get_width(), inputTexture.get_height()) - 1;
    return uint2(clamp(localPosition, int2(0), maximum));
}



kernel void aether_main(
    texture2d<half, access::read> inputTexture [[texture(0)]],
    texture2d<half, access::write> outputTexture [[texture(1)]],
    array<texture2d<half, access::read>, 8> layerTextures [[texture(2)]],
    array<texture2d<half, access::read>, 33> temporalTextures [[texture(10)]],
    constant AetherEffectRenderContextV2 *renderContext [[buffer(2)]],

    constant AetherEffectParameterBufferV2 *parameters [[buffer(0)]],
    device const float2 *pathPoints [[buffer(1)]],
    uint2 position [[thread_position_in_grid]]
) {
    if (position.x >= outputTexture.get_width() || position.y >= outputTexture.get_height()) return;
    float4 source = float4(inputTexture.read(aetherInputPosition(position, inputTexture, renderContext)));
    float brightness = parameters->records[0].value.x;
    float contrast = max(parameters->records[1].value.x, 0.0);
    bool useLegacy = parameters->records[2].value.x >= 0.5;

    float3 adjusted;
    if (useLegacy) {
        adjusted = (source.rgb - 0.5) * contrast + 0.5 + brightness;
    } else {
        adjusted = (source.rgb + brightness - 0.5) * contrast + 0.5;
    }
    outputTexture.write(half4(half3(clamp(adjusted, 0.0, 1.0)), half(source.a)), position);
}
