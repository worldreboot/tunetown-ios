#include <metal_stdlib>
using namespace metal;

struct RhythmVertexIn {
    float2 position;
    float4 color;
    float emissive;
};

struct RhythmDiamondInstance {
    float2 top;
    float2 left;
    float2 right;
    float2 bottom;
    float4 topColor;
    float4 bottomColor;
    float emissive;
};

struct RhythmParticleInstance {
    float2 center;
    float2 halfSize;
    float4 color;
    float emissive;
    float rotation;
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

struct RhythmBackdropUniforms {
    float2 textureSize;
    float2 drawableSize;
    float3 tint;
    float opacity;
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

vertex RhythmVertexOut rhythm_diamond_instance_vertex(
    uint vertexID [[vertex_id]],
    uint instanceID [[instance_id]],
    constant RhythmDiamondInstance *instances [[buffer(0)]]
) {
    RhythmDiamondInstance instance = instances[instanceID];
    uint localID = vertexID % 6;
    float4 midColor = (instance.topColor + instance.bottomColor) * 0.5;

    RhythmVertexOut out;
    switch (localID) {
    case 0:
        out.position = float4(instance.top, 0.0, 1.0);
        out.color = instance.topColor;
        break;
    case 1:
        out.position = float4(instance.left, 0.0, 1.0);
        out.color = midColor;
        break;
    case 2:
        out.position = float4(instance.right, 0.0, 1.0);
        out.color = midColor;
        break;
    case 3:
        out.position = float4(instance.bottom, 0.0, 1.0);
        out.color = instance.bottomColor;
        break;
    case 4:
        out.position = float4(instance.right, 0.0, 1.0);
        out.color = midColor;
        break;
    default:
        out.position = float4(instance.left, 0.0, 1.0);
        out.color = midColor;
        break;
    }
    out.emissive = instance.emissive;
    return out;
}

vertex RhythmVertexOut rhythm_particle_instance_vertex(
    uint vertexID [[vertex_id]],
    uint instanceID [[instance_id]],
    constant RhythmParticleInstance *instances [[buffer(0)]]
) {
    RhythmParticleInstance instance = instances[instanceID];
    uint localID = vertexID % 6;
    float2 corners[6] = {
        float2( 0.0,  1.0),
        float2(-1.0,  0.0),
        float2( 1.0,  0.0),
        float2( 0.0, -1.0),
        float2( 1.0,  0.0),
        float2(-1.0,  0.0)
    };
    float2 local = corners[localID] * instance.halfSize;
    float c = cos(instance.rotation);
    float s = sin(instance.rotation);
    float2 rotated = float2(local.x * c - local.y * s, local.x * s + local.y * c);

    RhythmVertexOut out;
    out.position = float4(instance.center + rotated, 0.0, 1.0);
    out.color = instance.color;
    out.emissive = instance.emissive;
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

fragment RhythmFragmentOut rhythm_backdrop_fragment(
    RhythmFullscreenOut in [[stage_in]],
    texture2d<float> backdropTexture [[texture(0)]],
    constant RhythmBackdropUniforms &uniforms [[buffer(0)]]
) {
    float viewAspect = uniforms.drawableSize.x / max(1.0, uniforms.drawableSize.y);
    float textureAspect = uniforms.textureSize.x / max(1.0, uniforms.textureSize.y);
    float2 sampleUV = in.uv;

    if (textureAspect > viewAspect) {
        float visibleWidth = viewAspect / textureAspect;
        sampleUV.x = (in.uv.x - 0.5) * visibleWidth + 0.5;
    } else {
        float visibleHeight = textureAspect / viewAspect;
        sampleUV.y = (in.uv.y - 0.5) * visibleHeight + 0.5;
    }

    float3 cover = backdropTexture.sample(rhythmPostSampler, sampleUV).rgb;
    float2 texel = 1.0 / max(uniforms.textureSize, float2(1.0));
    float2 blurRadius = texel * 10.0;
    cover = cover * 0.28;
    cover += backdropTexture.sample(rhythmPostSampler, sampleUV + float2( blurRadius.x, 0.0)).rgb * 0.10;
    cover += backdropTexture.sample(rhythmPostSampler, sampleUV + float2(-blurRadius.x, 0.0)).rgb * 0.10;
    cover += backdropTexture.sample(rhythmPostSampler, sampleUV + float2(0.0,  blurRadius.y)).rgb * 0.10;
    cover += backdropTexture.sample(rhythmPostSampler, sampleUV + float2(0.0, -blurRadius.y)).rgb * 0.10;
    cover += backdropTexture.sample(rhythmPostSampler, sampleUV + blurRadius).rgb * 0.08;
    cover += backdropTexture.sample(rhythmPostSampler, sampleUV - blurRadius).rgb * 0.08;
    cover += backdropTexture.sample(rhythmPostSampler, sampleUV + float2( blurRadius.x, -blurRadius.y)).rgb * 0.08;
    cover += backdropTexture.sample(rhythmPostSampler, sampleUV + float2(-blurRadius.x,  blurRadius.y)).rgb * 0.08;

    float luma = dot(cover, float3(0.2126, 0.7152, 0.0722));
    float3 saturated = mix(float3(luma), cover, 1.28);
    float3 tinted = mix(saturated, uniforms.tint, 0.24);
    float3 color = tinted * 0.42 + uniforms.tint * 0.06;

    RhythmFragmentOut out;
    out.scene = float4(color, uniforms.opacity);
    out.bright = float4(0.0);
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
    return float4(color, 1.0);
}
