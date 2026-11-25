#version 100

#ifdef GL_FRAGMENT_PRECISION_HIGH
    precision highp float;
#else
    precision mediump float;
#endif
precision highp int;
uniform 	mediump float _FresnelPower;
uniform 	mediump vec4 _FresnelColor;
uniform 	mediump vec4 _Albedo;
varying highp vec3 vs_TEXCOORD0;
varying highp vec3 vs_TEXCOORD1;
#define SV_Target0 gl_FragData[0]
mediump float u_xlat16_0;
void main()
{
    u_xlat16_0 = dot(vs_TEXCOORD0.xyz, vs_TEXCOORD1.xyz);
    u_xlat16_0 = clamp(u_xlat16_0, 0.0, 1.0);
    u_xlat16_0 = log2(u_xlat16_0);
    u_xlat16_0 = u_xlat16_0 * _FresnelPower;
    u_xlat16_0 = exp2(u_xlat16_0);
    SV_Target0.xyz = vec3(u_xlat16_0) * _FresnelColor.xyz + _Albedo.xyz;
    SV_Target0.w = _Albedo.w;
    return;
}