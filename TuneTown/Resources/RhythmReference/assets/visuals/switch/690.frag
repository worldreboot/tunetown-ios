#version 100

#ifdef GL_FRAGMENT_PRECISION_HIGH
    precision highp float;
#else
    precision mediump float;
#endif
precision highp int;
uniform 	float _FadeEndTime;
uniform 	float _FadeDuration;
uniform 	mediump float _SolidColorOverride;
uniform 	mediump vec4 _SolidColor;
uniform lowp sampler2D _Albedo;
uniform lowp sampler2D _MatCap;
varying mediump float vs_FLOAT0;
varying mediump vec2 vs_TEXCOORD0;
varying mediump vec2 vs_TEXCOORD2;
varying mediump vec2 vs_TEXCOORD3;
#define SV_Target0 gl_FragData[0]
float u_xlat0;
mediump vec4 u_xlat16_0;
lowp vec3 u_xlat10_0;
mediump float u_xlat16_1;
mediump vec4 u_xlat16_2;
lowp vec3 u_xlat10_2;
void main()
{
    u_xlat0 = (-vs_TEXCOORD3.x) + _FadeEndTime;
    u_xlat0 = u_xlat0 / _FadeDuration;
    u_xlat0 = clamp(u_xlat0, 0.0, 1.0);
    u_xlat0 = (-u_xlat0) + 1.0;
    u_xlat16_1 = u_xlat0 * vs_FLOAT0;
    u_xlat10_0.xyz = texture2D(_Albedo, vs_TEXCOORD0.xy).xyz;
    u_xlat10_2.xyz = texture2D(_MatCap, vs_TEXCOORD2.xy).xyz;
    u_xlat16_0.xyz = u_xlat10_0.xyz + u_xlat10_2.xyz;
    u_xlat16_0.w = 1.0;
    u_xlat16_2 = (-u_xlat16_0) + _SolidColor;
    u_xlat16_0 = vec4(_SolidColorOverride) * u_xlat16_2 + u_xlat16_0;
    SV_Target0.w = u_xlat16_1 * u_xlat16_0.w;
    SV_Target0.xyz = u_xlat16_0.xyz;
    return;
}