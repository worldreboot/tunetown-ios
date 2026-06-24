#include <metal_stdlib>
using namespace metal;

struct RhythmVertexIn {
    float2 position;
    float4 color;
    float emissive;
};

struct RhythmVertexOut {
    float4 position [[position]];
    float4 color;
    float emissive;
};

struct RhythmFragmentOut {
    float4 scene [[color(0)]];
    float4 bright [[color(1)]];
};

struct RhythmFullscreenOut {
    float4 position [[position]];
    float2 uv;
};

struct RhythmBloomUniforms {
    float2 texelSize;
    float2 direction;
    float intensity;
    float threshold;
};

constexpr sampler rhythmPostSampler(coord::normalized, address::clamp_to_edge, filter::linear);

vertex RhythmVertexOut rhythm_vertex(
    uint vertexID [[vertex_id]],
    constant RhythmVertexIn *vertices [[buffer(0)]]
) {
    RhythmVertexIn inputVertex = vertices[vertexID];
    RhythmVertexOut out;
    out.position = float4(inputVertex.position, 0.0, 1.0);
    out.color = inputVertex.color;
    out.emissive = inputVertex.emissive;
    return out;
}

fragment RhythmFragmentOut rhythm_fragment(RhythmVertexOut in [[stage_in]]) {
    RhythmFragmentOut out;
    float alpha = saturate(in.color.a);
    float emission = max(0.0, in.emissive);
    float brightAlpha = saturate(alpha * emission);

    out.scene = in.color;
    out.bright = float4(in.color.rgb * brightAlpha, brightAlpha);
    return out;
}

vertex RhythmFullscreenOut rhythm_fullscreen_vertex(uint vertexID [[vertex_id]]) {
    float2 positions[3] = {
        float2(-1.0, -1.0),
        float2( 3.0, -1.0),
        float2(-1.0,  3.0)
    };

    float2 position = positions[vertexID];
    RhythmFullscreenOut out;
    out.position = float4(position, 0.0, 1.0);
    out.uv = float2((position.x + 1.0) * 0.5, (1.0 - position.y) * 0.5);
    return out;
}

fragment float4 rhythm_bloom_downsample(
    RhythmFullscreenOut in [[stage_in]],
    texture2d<float> sourceTexture [[texture(0)]],
    constant RhythmBloomUniforms &uniforms [[buffer(0)]]
) {
    float2 d = uniforms.texelSize;
    float4 color = sourceTexture.sample(rhythmPostSampler, in.uv) * 0.40;
    color += sourceTexture.sample(rhythmPostSampler, in.uv + float2( d.x,  d.y)) * 0.15;
    color += sourceTexture.sample(rhythmPostSampler, in.uv + float2(-d.x,  d.y)) * 0.15;
    color += sourceTexture.sample(rhythmPostSampler, in.uv + float2( d.x, -d.y)) * 0.15;
    color += sourceTexture.sample(rhythmPostSampler, in.uv + float2(-d.x, -d.y)) * 0.15;

    float luma = dot(color.rgb, float3(0.2126, 0.7152, 0.0722));
    float gate = smoothstep(uniforms.threshold, uniforms.threshold + 0.18, max(luma, color.a));
    return float4(color.rgb * gate, color.a * gate);
}

fragment float4 rhythm_bloom_blur(
    RhythmFullscreenOut in [[stage_in]],
    texture2d<float> sourceTexture [[texture(0)]],
    constant RhythmBloomUniforms &uniforms [[buffer(0)]]
) {
    float2 offset = uniforms.direction * uniforms.texelSize;
    float4 color = sourceTexture.sample(rhythmPostSampler, in.uv) * 0.22702703;
    color += sourceTexture.sample(rhythmPostSampler, in.uv + offset * 1.38461538) * 0.31621622;
    color += sourceTexture.sample(rhythmPostSampler, in.uv - offset * 1.38461538) * 0.31621622;
    color += sourceTexture.sample(rhythmPostSampler, in.uv + offset * 3.23076923) * 0.07027027;
    color += sourceTexture.sample(rhythmPostSampler, in.uv - offset * 3.23076923) * 0.07027027;
    return color;
}

fragment float4 rhythm_bloom_composite(
    RhythmFullscreenOut in [[stage_in]],
    texture2d<float> sceneTexture [[texture(0)]],
    texture2d<float> bloomTexture [[texture(1)]],
    constant RhythmBloomUniforms &uniforms [[buffer(0)]]
) {
    float4 scene = sceneTexture.sample(rhythmPostSampler, in.uv);
    float4 bloom = bloomTexture.sample(rhythmPostSampler, in.uv);
    float3 color = scene.rgb + bloom.rgb * uniforms.intensity;
    float alpha = saturate(max(scene.a, bloom.a * uniforms.intensity * 0.72));
    return float4(color, alpha);
}
