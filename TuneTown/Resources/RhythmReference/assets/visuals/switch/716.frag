#version 300 es

precision highp float;
precision highp int;
#define HLSLCC_ENABLE_UNIFORM_BUFFERS 1
#if HLSLCC_ENABLE_UNIFORM_BUFFERS
#define UNITY_UNIFORM
#else
#define UNITY_UNIFORM uniform
#endif
#define UNITY_SUPPORTS_UNIFORM_LOCATION 1
#if UNITY_SUPPORTS_UNIFORM_LOCATION
#define UNITY_LOCATION(x) layout(location = x)
#define UNITY_BINDING(x) layout(binding = x, std140)
#else
#define UNITY_LOCATION(x)
#define UNITY_BINDING(x) layout(std140)
#endif
uniform 	float _AdditiveScale;
uniform 	mediump vec4 _TintColor;
uniform 	float _InteractionAlpha;
uniform 	float _FadeEndTime;
uniform 	float _FadeDuration;
uniform 	mediump float _SolidColorOverride;
uniform 	mediump vec4 _SolidColor;
UNITY_LOCATION(0) uniform mediump sampler2D _HazeTexture;
in mediump float vs_FLOAT0;
in mediump vec2 vs_TEXCOORD0;
in mediump vec2 vs_TEXCOORD2;
layout(location = 0) out mediump vec4 SV_Target0;
vec4 u_xlat0;
mediump vec4 u_xlat16_0;
mediump float u_xlat16_1;
vec4 u_xlat2;
void main()
{
    u_xlat0.x = (-vs_TEXCOORD2.x) + _FadeEndTime;
    u_xlat0.x = u_xlat0.x / _FadeDuration;
    u_xlat0.x = clamp(u_xlat0.x, 0.0, 1.0);
    u_xlat0.x = (-u_xlat0.x) + 1.0;
    u_xlat16_1 = u_xlat0.x * vs_FLOAT0;
    u_xlat16_0 = texture(_HazeTexture, vs_TEXCOORD0.xy);
    u_xlat2 = vec4(_AdditiveScale) * _TintColor;
    u_xlat0 = u_xlat16_0 * u_xlat2;
    u_xlat2 = u_xlat0 * _SolidColor;
    u_xlat16_0 = (-u_xlat0) * _SolidColor + _SolidColor;
    u_xlat16_0 = vec4(_SolidColorOverride) * u_xlat16_0 + u_xlat2;
    u_xlat2.x = vs_FLOAT0 * _InteractionAlpha;
    u_xlat2.x = u_xlat16_0.w * u_xlat2.x;
    SV_Target0.xyz = u_xlat16_0.xyz;
    SV_Target0.w = u_xlat16_1 * u_xlat2.x;
    return;
}