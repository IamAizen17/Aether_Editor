#include <metal_stdlib>
using namespace metal;

struct AetherEffectParameterHeader { uint magic, version, recordCount, pathPointCount; };
struct AetherEffectParameterRecord {
    uint keyHash, typeTag, flags, pathPayloadOffset;
    float4 payload;
};
struct AetherEffectParameterBufferV2 {
    AetherEffectParameterHeader header;
    AetherEffectParameterRecord records[64];
};

// Manifest order:
// 0 angle  1 amount  2 center  3 radial(boolean)  4 mix

kernel void aether_main(
    texture2d<half, access::read> inputTexture [[texture(0)]],
    texture2d<half, access::write> outputTexture [[texture(1)]],
    constant AetherEffectParameterBufferV2 &params [[buffer(0)]],
    device const float2 *pathPoints [[buffer(1)]],
    uint2 position [[thread_position_in_grid]]
) {
    const uint wu = outputTexture.get_width();
    const uint hu = outputTexture.get_height();
    if (position.x >= wu || position.y >= hu) return;
    const float w = float(wu), h = float(hu);

    const float angleDeg = params.records[0].payload.x;
    const float amount   = params.records[1].payload.x;
    const float2 center  = params.records[2].payload.xy;
    const bool  radial   = params.records[3].payload.x > 0.5;
    const float mixAmt   = clamp(params.records[4].payload.x, 0.0, 1.0);

    float2 offsetPx;
    if (radial) {
        const float2 centerPx = center * float2(w, h);
        const float2 d = float2(float(position.x) + 0.5, float(position.y) + 0.5) - centerPx;
        const float halfDiag = 0.5 * sqrt(w * w + h * h);
        offsetPx = (d / max(halfDiag, 1.0)) * amount;
    } else {
        const float rad = angleDeg * 3.14159265 / 180.0;
        offsetPx = float2(cos(rad), sin(rad)) * amount;
    }

    const int2 ip = int2(int(position.x), int(position.y));
    const int2 maxP = int2(int(wu) - 1, int(hu) - 1);
    const int2 off = int2(round(offsetPx));
    const int2 pR = clamp(ip + off, int2(0, 0), maxP);
    const int2 pB = clamp(ip - off, int2(0, 0), maxP);

    const half4 cR = inputTexture.read(uint2(pR));
    const half4 cG = inputTexture.read(position);
    const half4 cB = inputTexture.read(uint2(pB));

    const half4 aberrated = half4(cR.r, cG.g, cB.b, cG.a);
    outputTexture.write(mix(cG, aberrated, half(mixAmt)), position);
}
