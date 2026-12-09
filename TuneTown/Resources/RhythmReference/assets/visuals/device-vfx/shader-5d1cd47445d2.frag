#version 100

#ifdef GL_FRAGMENT_PRECISION_HIGH
    precision highp float;
#else
    precision mediump float;
#endif
precision highp int;
uniform 	vec4 _Time;
uniform 	float _Strength;
uniform 	vec4 _Speed;
uniform lowp sampler2D _NoiseTex;
uniform lowp sampler2D _MainTex;
varying highp vec2 vs_TEXCOORD0;
highp vec4 phase0_Input0_0;
varying highp vec2 vs_TEXCOORD1;
#define SV_Target0 gl_FragData[0]
vec4 u_xlat0;
lowp vec4 u_xlat10_0;
mediump float u_xlat16_1;
lowp float u_xlat10_2;
void main()
{
    phase0_Input0_0 = vec4(vs_TEXCOORD0, vs_TEXCOORD1);
    u_xlat0 = _Time.xxxx * _Speed;
    u_xlat0 = fract(u_xlat0);
    u_xlat0 = u_xlat0 + phase0_Input0_0;
    u_xlat10_0.x = texture2D(_NoiseTex, u_xlat0.xy).x;
    u_xlat10_2 = texture2D(_NoiseTex, u_xlat0.zw).x;
    u_xlat16_1 = u_xlat10_0.x + u_xlat10_0.x;
    u_xlat0.x = u_xlat16_1 * u_xlat10_2 + _Strength;
    u_xlat0.y = 0.5;
    u_xlat10_0 = texture2D(_MainTex, u_xlat0.xy);
    SV_Target0 = u_xlat10_0;
    return;
}