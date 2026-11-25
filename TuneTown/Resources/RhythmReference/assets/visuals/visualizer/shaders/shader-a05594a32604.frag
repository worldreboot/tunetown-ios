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
uniform 	mediump vec4 _Tint;
uniform lowp sampler2D _NoiseTex;
varying highp vec2 vs_TEXCOORD0;
#define SV_Target0 gl_FragData[0]
vec4 u_xlat0;
mediump vec2 u_xlat16_0;
vec4 u_xlat1;
lowp vec2 u_xlat10_1;
mediump vec2 u_xlat16_2;
float u_xlat3;
mediump float u_xlat16_4;
float u_xlat5;
bool u_xlatb5;
mediump float u_xlat16_6;
mediump float u_xlat16_8;
lowp vec2 u_xlat10_9;
bool u_xlatb9;
mediump float u_xlat16_12;
void main()
{
    u_xlat16_0.xy = vs_TEXCOORD0.xy * vec2(0.25, 0.25) + vec2(-0.125, -0.125);
    u_xlat16_8 = max(abs(u_xlat16_0.y), abs(u_xlat16_0.x));
    u_xlat16_8 = float(1.0) / u_xlat16_8;
    u_xlat16_12 = min(abs(u_xlat16_0.y), abs(u_xlat16_0.x));
    u_xlat16_8 = u_xlat16_8 * u_xlat16_12;
    u_xlat16_12 = u_xlat16_8 * u_xlat16_8;
    u_xlat1.x = u_xlat16_12 * 0.0208350997 + -0.0851330012;
    u_xlat1.x = u_xlat16_12 * u_xlat1.x + 0.180141002;
    u_xlat1.x = u_xlat16_12 * u_xlat1.x + -0.330299497;
    u_xlat1.x = u_xlat16_12 * u_xlat1.x + 0.999866009;
    u_xlat5 = u_xlat16_8 * u_xlat1.x;
    u_xlat5 = u_xlat5 * -2.0 + 1.57079637;
    u_xlatb9 = abs(u_xlat16_0.y)<abs(u_xlat16_0.x);
    u_xlat5 = u_xlatb9 ? u_xlat5 : float(0.0);
    u_xlat1.x = u_xlat16_8 * u_xlat1.x + u_xlat5;
    u_xlatb5 = u_xlat16_0.y<(-u_xlat16_0.y);
    u_xlat5 = u_xlatb5 ? -3.14159274 : float(0.0);
    u_xlat1.x = u_xlat5 + u_xlat1.x;
    u_xlat16_8 = min(u_xlat16_0.y, u_xlat16_0.x);
    u_xlatb5 = u_xlat16_8<(-u_xlat16_8);
    u_xlat16_8 = max(u_xlat16_0.y, u_xlat16_0.x);
    u_xlat16_0.x = dot(u_xlat16_0.xy, u_xlat16_0.xy);
    u_xlat16_0.x = sqrt(u_xlat16_0.x);
    u_xlatb9 = u_xlat16_8>=(-u_xlat16_8);
    u_xlatb5 = u_xlatb9 && u_xlatb5;
    u_xlat1.x = (u_xlatb5) ? (-u_xlat1.x) : u_xlat1.x;
    u_xlat16_2.y = u_xlat1.x * 0.159235656;
    u_xlat1 = _Time.xxxx * _Speed;
    u_xlat1 = fract(u_xlat1);
    u_xlat16_4 = u_xlat16_0.x * 3.0 + 0.349999994;
    u_xlat16_0.y = min(u_xlat16_4, 1.0);
    u_xlat16_8 = u_xlat16_0.x + u_xlat16_0.x;
    u_xlat16_0.x = u_xlat16_0.x * 9.0;
    u_xlat16_0.x = min(u_xlat16_0.x, 1.0);
    u_xlat16_0.xy = (-u_xlat16_0.xy) + vec2(1.0, 1.10000002);
    u_xlat3 = u_xlat16_0.x * _Strength;
    u_xlat16_2.x = u_xlat16_0.y * u_xlat16_8;
    u_xlat0 = u_xlat1 + u_xlat16_2.xyxy;
    u_xlat10_1.xy = texture2D(_NoiseTex, u_xlat0.zw).xy;
    u_xlat10_9.xy = texture2D(_NoiseTex, u_xlat0.xy).xy;
    u_xlat16_2.x = u_xlat10_9.x * 10.0;
    u_xlat16_2.x = u_xlat10_1.x * u_xlat16_2.x;
    u_xlat16_2.x = u_xlat10_1.y * u_xlat16_2.x;
    u_xlat16_6 = u_xlat10_9.y + 0.5;
    u_xlat16_6 = clamp(u_xlat16_6, 0.0, 1.0);
    u_xlat16_6 = u_xlat16_6 * 0.150000006;
    u_xlat16_2.x = u_xlat16_2.x * u_xlat10_9.y + u_xlat16_6;
    u_xlat0 = _Tint + vec4(-0.0, -0.0, -0.0, -1.0);
    u_xlat0 = u_xlat16_2.xxxx * u_xlat0 + vec4(0.0, 0.0, 0.0, 1.0);
    u_xlat0 = u_xlat0 * vec4(u_xlat3);
    SV_Target0 = u_xlat0;
    return;
}