// Круглый радар с картой: показывает кусок карты мира вокруг игрока, повёрнутый по взгляду, внутри круга.
texture gMap;
float2 gCenter = float2(0.5, 0.5);   // положение игрока на карте (0..1)
float  gSpan   = 0.04;               // какая доля ширины карты видна по диаметру радара
float2 gRotCS  = float2(1.0, 0.0);   // cos и sin угла взгляда

sampler MapSampler = sampler_state
{
    Texture   = (gMap);
    MinFilter = Linear;
    MagFilter = Linear;
    MipFilter = Linear;
    AddressU  = Clamp;
    AddressV  = Clamp;
};

float4 PS(float2 tc : TEXCOORD0, float4 diff : COLOR0) : COLOR0
{
    float2 p = tc - 0.5;
    float2 q = float2(p.x * gRotCS.x - p.y * gRotCS.y, p.x * gRotCS.y + p.y * gRotCS.x);
    float4 col = tex2D(MapSampler, gCenter + q * gSpan);
    col.rgb *= 0.92;
    col.a = saturate((0.5 - length(p)) * 60.0);
    return col * diff;
}

technique RadarMap
{
    pass P0
    {
        PixelShader = compile ps_2_0 PS();
    }
}
