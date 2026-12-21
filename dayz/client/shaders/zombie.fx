// Зомби-вид (client/zombieskin.lua): родная текстура педа x оверлей (client/textures/zombie/*.png) x 2.
// Серый 128 в оверлее ничего не меняет, светлее — осветляет, темнее — затемняет, цвет красит.
// Родную текстуру читаем явно (Sampler0), освещение считаем сами и не берём цвет вершин (у педов он может быть нулевым -> чёрный пед).
float4x4 gWorld : WORLD;
float4x4 gWorldViewProjection : WORLDVIEWPROJECTION;
texture gOverlay;

sampler Sampler0 : register(s0);
sampler Sampler1 = sampler_state
{
    Texture   = (gOverlay);
    MinFilter = Linear;
    MagFilter = Linear;
    MipFilter = Linear;
    AddressU  = Wrap;
    AddressV  = Wrap;
};

struct VSIn { float4 Pos : POSITION; float3 N : NORMAL; float2 Tex : TEXCOORD0; };
struct PSIn { float4 Pos : POSITION; float2 Tex : TEXCOORD0; float Lit : TEXCOORD1; };

PSIn VS(VSIn i)
{
    PSIn o;
    o.Pos = mul(i.Pos, gWorldViewProjection);
    o.Tex = i.Tex;
    float3 n = normalize(mul(i.N, (float3x3)gWorld));
    o.Lit = 0.62 + 0.38 * saturate(dot(n, normalize(float3(0.35, 0.35, 0.87))));
    return o;
}

float4 PS(PSIn i) : COLOR0
{
    float4 b = tex2D(Sampler0, i.Tex);
    float3 o = tex2D(Sampler1, i.Tex).rgb * 2.0;
    return float4(b.rgb * o * i.Lit, b.a);
}

technique Zombie
{
    pass P0
    {
        VertexShader = compile vs_2_0 VS();
        PixelShader  = compile ps_2_0 PS();
    }
}
