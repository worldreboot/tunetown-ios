#version 100

#ifdef GL_FRAGMENT_PRECISION_HIGH
    precision highp float;
#else
    precision mediump float;
#endif
precision highp int;
uniform 	mediump float _SolidColorOverride;
uniform 	vec4 _SolidColor;
uniform lowp sampler2D _Albedo;
uniform lowp sampler2D _MatCap;
varying mediump float vs_FLOAT0;
varying mediump vec2 vs_TEXCOORD0;
varying mediump vec2 vs_TEXCOORD2;
#define SV_Target0 gl_FragData[0]
vec4 u_xlat0;
mediump vec4 u_xlat16_0;
lowp vec3 u_xlat10_0;
vec4 u_xlat1;
lowp vec3 u_xlat10_1;
void main()
{
    u_xlat10_0.xyz = texture2D(_Albedo, vs_TEXCOORD0.xy).xyz;
    u_xlat10_1.xyz = texture2D(_MatCap, vs_TEXCOORD2.xy).xyz;
    u_xlat16_0.xyz = u_xlat10_0.xyz + u_xlat10_1.xyz;
    u_xlat16_0.w = 1.0;
    u_xlat1 = (-u_xlat16_0) + _SolidColor;
    u_xlat0 = vec4(_SolidColorOverride) * u_xlat1 + u_xlat16_0;
    SV_Target0.w = u_xlat0.w * vs_FLOAT0;
    SV_Target0.xyz = u_xlat0.xyz;
    return;
}