#version 100

uniform 	vec4 hlslcc_mtx4x4unity_ObjectToWorld[4];
uniform 	vec4 hlslcc_mtx4x4unity_MatrixVP[4];
uniform 	vec4 _TrackBendData;
uniform 	vec4 _TrackFadeData;
uniform 	vec2 _TrackBendDirection;
uniform 	mediump vec4 _MainTex_ST;
uniform 	vec4 _Color;
attribute highp vec4 in_POSITION0;
attribute mediump vec4 in_COLOR0;
attribute highp vec2 in_TEXCOORD0;
varying mediump vec4 vs_COLOR0;
varying highp vec2 vs_TEXCOORD0;
vec4 u_xlat0;
mediump vec4 u_xlat16_1;
mediump vec4 u_xlat16_2;
mediump vec3 u_xlat16_4;
void main()
{
    u_xlat0.xyz = in_POSITION0.yyy * hlslcc_mtx4x4unity_ObjectToWorld[1].xyz;
    u_xlat0.xyz = hlslcc_mtx4x4unity_ObjectToWorld[0].xyz * in_POSITION0.xxx + u_xlat0.xyz;
    u_xlat0.xyz = hlslcc_mtx4x4unity_ObjectToWorld[2].xyz * in_POSITION0.zzz + u_xlat0.xyz;
    u_xlat0.xyz = hlslcc_mtx4x4unity_ObjectToWorld[3].xyz * in_POSITION0.www + u_xlat0.xyz;
    u_xlat16_1.xy = (-_TrackFadeData.yx);
    u_xlat16_1.zw = (-_TrackBendData.yx);
    u_xlat16_1 = u_xlat0.zyzy + u_xlat16_1;
    u_xlat16_2.xy = u_xlat16_1.xy / _TrackFadeData.wz;
    u_xlat16_2.zw = u_xlat16_1.zw / _TrackBendData.wz;
    u_xlat16_1.xy = max(u_xlat16_2.yw, u_xlat16_2.xz);
    u_xlat16_1.xy = clamp(u_xlat16_1.xy, 0.0, 1.0);
    u_xlat16_4.x = u_xlat16_1.y * u_xlat16_1.y;
    u_xlat16_1.x = (-u_xlat16_1.x) + 1.0;
    u_xlat16_2.yz = u_xlat16_4.xx * _TrackBendDirection.xy;
    u_xlat16_2.x = 0.0;
    u_xlat16_4.xyz = u_xlat0.xyz + u_xlat16_2.xyz;
    u_xlat0 = u_xlat16_4.yyyy * hlslcc_mtx4x4unity_MatrixVP[1];
    u_xlat0 = hlslcc_mtx4x4unity_MatrixVP[0] * u_xlat16_4.xxxx + u_xlat0;
    u_xlat0 = hlslcc_mtx4x4unity_MatrixVP[2] * u_xlat16_4.zzzz + u_xlat0;
    gl_Position = u_xlat0 + hlslcc_mtx4x4unity_MatrixVP[3];
    u_xlat0 = in_COLOR0 * _Color;
    vs_COLOR0.w = u_xlat16_1.x * u_xlat0.w;
    vs_COLOR0.xyz = u_xlat0.xyz;
    vs_TEXCOORD0.xy = in_TEXCOORD0.xy * _MainTex_ST.xy + _MainTex_ST.zw;
    return;
}