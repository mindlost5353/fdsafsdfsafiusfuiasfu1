// Тепловизор: тело игрока целиком красное, края горят ярче (контур по нормалям).
// Накладывается на текстуры игрока (client/vision.lua); тепловизорный пост-эффект (thermal.fx) этот цвет не перекрашивает.
float4x4 gWorld : WORLD;
float4x4 gWorldViewProjection : WORLDVIEWPROJECTION;
float3 gCameraPosition : CAMERAPOSITION;
float gTime : TIME;

struct VSIn  { float4 Pos : POSITION; float3 N : NORMAL; };
struct PSIn  { float4 Pos : POSITION; float Rim : TEXCOORD0; };

PSIn VS(VSIn i)
{
    PSIn o;
    o.Pos = mul(i.Pos, gWorldViewProjection);
    float3 wp = mul(i.Pos, gWorld).xyz;
    float3 n = normalize(mul(i.N, (float3x3)gWorld));
    float3 v = normalize(gCameraPosition - wp);
    o.Rim = 1.0 - saturate(dot(n, v));
    return o;
}

float4 PS(PSIn i) : COLOR0
{
    float pulse = 0.97 + 0.03 * sin(gTime * 3.0);
    float r = i.Rim * i.Rim;
    float3 col = lerp(float3(0.96, 0.03, 0.03), float3(1.0, 0.30, 0.22), r);
    return float4(col * pulse, 1.0);
}

technique tec0
{
    pass P0
    {
        VertexShader = compile vs_2_0 VS();
        PixelShader  = compile ps_2_0 PS();
    }
}
