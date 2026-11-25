#version 100
#extension GL_EXT_frag_depth : require

precision highp float;
precision highp int;
#define HLSLCC_ENABLE_UNIFORM_BUFFERS 1
#if HLSLCC_ENABLE_UNIFORM_BUFFERS
#define UNITY_UNIFORM
#else
#define UNITY_UNIFORM uniform
#endif
#define UNITY_SUPPORTS_UNIFORM_LOCATION 0
#if UNITY_SUPPORTS_UNIFORM_LOCATION
#define UNITY_LOCATION(x) layout(location = x)
#define UNITY_BINDING(x) layout(binding = x, std140)
#else
#define UNITY_LOCATION(x)
#define UNITY_BINDING(x) layout(std140)
#endif
uniform 	mediump float _SolidColorOverride;
uniform 	mediump vec4 _SolidColor;
UNITY_LOCATION(0) uniform mediump sampler2D _Albedo;
UNITY_LOCATION(1) uniform mediump sampler2D _MatCap;
varying highp float vs_FLOAT0;
varying highp vec2 vs_TEXCOORD0;
varying highp vec2 vs_TEXCOORD2;
varying highp vec2 vs_TEXCOORD3;
#define SV_Target0 gl_FragColor
mediump vec4 u_xlat16_0;
mediump vec3 u_xlat10_0;
mediump vec4 u_xlat16_1;
float u_xlat2;
void main()
{
    u_xlat10_0.xyz = texture2D(_Albedo, vs_TEXCOORD0.xy).xyz;
    u_xlat16_1.xyz = texture2D(_MatCap, vs_TEXCOORD2.xy).xyz;
    u_xlat16_0.xyz = u_xlat10_0.xyz + u_xlat16_1.xyz;
    u_xlat16_0.w = 1.0;
    u_xlat16_1 = (-u_xlat16_0) + _SolidColor;
    u_xlat16_0 = vec4(_SolidColorOverride) * u_xlat16_1 + u_xlat16_0;
    u_xlat2 = u_xlat16_0.w * vs_FLOAT0;
    SV_Target0.xyz = u_xlat16_0.xyz;
    SV_Target0.w = u_xlat2;
    gl_FragDepthEXT = vs_TEXCOORD3.x;
    return;
}