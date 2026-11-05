#version 100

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
uniform 	vec4 hlslcc_mtx4x4unity_ObjectToWorld[4];
uniform 	vec4 hlslcc_mtx4x4unity_WorldToObject[4];
uniform 	vec4 hlslcc_mtx4x4unity_MatrixV[4];
uniform 	vec4 hlslcc_mtx4x4unity_MatrixVP[4];
uniform 	vec4 _TrackBendData;
uniform 	vec4 _TrackFadeData;
uniform 	vec2 _TrackBendDirection;
uniform 	mediump vec4 _Albedo_ST;
uniform 	int _VectorsPerSegment;
uniform 	float _InteractionAlpha;
uniform 	float _DepthValueOffset;
uniform 	vec4 _Vectors[256];
attribute highp vec4 in_POSITION0;
attribute highp vec3 in_NORMAL0;
attribute highp vec3 in_TANGENT0;
attribute highp vec2 in_TEXCOORD0;
attribute highp vec2 in_TEXCOORD1;
attribute highp vec2 in_TEXCOORD2;
varying highp float vs_FLOAT0;
varying highp vec2 vs_TEXCOORD0;
varying highp vec3 vs_TEXCOORD1;
varying highp vec2 vs_TEXCOORD2;
varying highp vec2 vs_TEXCOORD3;
vec3 u_xlat0;
int u_xlati0;
vec4 u_xlat1;
mediump vec4 u_xlat16_1;
mediump vec4 u_xlat16_2;
float u_xlat3;
vec3 u_xlat4;
vec3 u_xlat5;
ivec2 u_xlati5;
mediump float u_xlat16_7;
vec2 u_xlat10;
float u_xlat15;
void main()
{
    u_xlati0 = int(in_TEXCOORD1.x);
    u_xlati5.xy = ivec2(_VectorsPerSegment) * ivec2(u_xlati0) + ivec2(1, 2);
    u_xlati0 = u_xlati0 * _VectorsPerSegment;
    u_xlat1.xy = (-_Vectors[u_xlati5.y].xy) + _Vectors[u_xlati5.y].zw;
    u_xlat10.xy = in_TEXCOORD2.xx * u_xlat1.xy + _Vectors[u_xlati5.y].xy;
    u_xlat1.xy = (-_Vectors[u_xlati5.x].xy) + _Vectors[u_xlati5.x].zw;
    u_xlat1.xy = in_TEXCOORD2.xx * u_xlat1.xy + _Vectors[u_xlati5.x].xy;
    u_xlat5.xy = u_xlat10.xy + (-u_xlat1.xy);
    u_xlat5.xy = in_TEXCOORD2.yy * u_xlat5.xy + u_xlat1.xy;
    u_xlat1.xyz = in_POSITION0.yyy * hlslcc_mtx4x4unity_ObjectToWorld[1].xyz;
    u_xlat1.xyz = hlslcc_mtx4x4unity_ObjectToWorld[0].xyz * u_xlat5.xxx + u_xlat1.xyz;
    u_xlat5.xyz = hlslcc_mtx4x4unity_ObjectToWorld[2].xyz * u_xlat5.yyy + u_xlat1.xyz;
    u_xlat5.xyz = hlslcc_mtx4x4unity_ObjectToWorld[3].xyz * in_POSITION0.www + u_xlat5.xyz;
    u_xlat16_1.xy = (-_TrackFadeData.yx);
    u_xlat16_1.zw = (-_TrackBendData.yx);
    u_xlat16_1 = u_xlat5.zyzy + u_xlat16_1;
    u_xlat16_2.xy = u_xlat16_1.xy / _TrackFadeData.wz;
    u_xlat16_2.zw = u_xlat16_1.zw / _TrackBendData.wz;
    u_xlat16_2.xy = max(u_xlat16_2.yw, u_xlat16_2.xz);
    u_xlat16_2.xy = clamp(u_xlat16_2.xy, 0.0, 1.0);
    u_xlat16_7 = u_xlat16_2.y * u_xlat16_2.y;
    u_xlat16_2.x = (-u_xlat16_2.x) + 1.0;
    vs_FLOAT0 = u_xlat16_2.x * _InteractionAlpha;
    u_xlat16_2.yz = vec2(u_xlat16_7) * _TrackBendDirection.xy;
    u_xlat16_2.x = 0.0;
    u_xlat16_2.xyz = u_xlat5.xyz + u_xlat16_2.xyz;
    u_xlat1 = u_xlat16_2.yyyy * hlslcc_mtx4x4unity_MatrixVP[1];
    u_xlat1 = hlslcc_mtx4x4unity_MatrixVP[0] * u_xlat16_2.xxxx + u_xlat1;
    u_xlat1 = hlslcc_mtx4x4unity_MatrixVP[2] * u_xlat16_2.zzzz + u_xlat1;
    gl_Position = u_xlat1 + hlslcc_mtx4x4unity_MatrixVP[3];
    vs_TEXCOORD0.xy = in_TEXCOORD0.xy * _Albedo_ST.xy + _Albedo_ST.zw;
    u_xlat5.x = (-_Vectors[u_xlati0].x) + _Vectors[u_xlati0].y;
    u_xlat0.x = in_TEXCOORD2.y * u_xlat5.x + _Vectors[u_xlati0].x;
    u_xlat3 = cos(u_xlat0.x);
    u_xlat0.x = sin(u_xlat0.x);
    u_xlat0.xy = u_xlat0.xx * in_NORMAL0.zx;
    u_xlat4.x = in_NORMAL0.x * u_xlat3 + (-u_xlat0.x);
    u_xlat4.z = in_NORMAL0.z * u_xlat3 + u_xlat0.y;
    u_xlat4.y = in_NORMAL0.y;
    u_xlat0.x = dot(u_xlat4.xyz, hlslcc_mtx4x4unity_WorldToObject[0].xyz);
    u_xlat0.y = dot(u_xlat4.xyz, hlslcc_mtx4x4unity_WorldToObject[1].xyz);
    u_xlat0.z = dot(u_xlat4.xyz, hlslcc_mtx4x4unity_WorldToObject[2].xyz);
    u_xlat15 = dot(u_xlat0.xyz, u_xlat0.xyz);
    u_xlat15 = inversesqrt(u_xlat15);
    u_xlat0.xyz = vec3(u_xlat15) * u_xlat0.xyz;
    vs_TEXCOORD1.xyz = u_xlat0.xyz;
    u_xlat5.xz = u_xlat0.yy * hlslcc_mtx4x4unity_MatrixV[1].xy;
    u_xlat0.xy = hlslcc_mtx4x4unity_MatrixV[0].xy * u_xlat0.xx + u_xlat5.xz;
    u_xlat0.xy = hlslcc_mtx4x4unity_MatrixV[2].xy * u_xlat0.zz + u_xlat0.xy;
    vs_TEXCOORD2.xy = u_xlat0.xy * vec2(0.5, 0.5) + vec2(0.5, 0.5);
    vs_TEXCOORD3.x = in_TANGENT0.x + _DepthValueOffset;
    vs_TEXCOORD3.y = 0.0;
    return;
}