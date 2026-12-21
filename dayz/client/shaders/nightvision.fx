// Очки ночного видения: мягкое усиление света, спокойный зелёный оттенок.
// Без шума, зерна и мерцания; яркое не выжигается в белый (плавная тональная кривая), по краям лёгкое затемнение.
texture ScreenTex;
float2 Texel = float2(0.0005, 0.0009);
float Gain = 7.0;     // насколько усиливается свет
float Mix = 1.0;      // 0 — обычная картинка, 1 — полный эффект (плавное включение)

sampler2D S = sampler_state
{
    Texture = (ScreenTex);
    AddressU = Clamp; AddressV = Clamp;
    MinFilter = Linear; MagFilter = Linear;
};

float4 PS(float2 uv : TEXCOORD0, float4 diff : COLOR0) : COLOR0
{
    float3 c0 = tex2D(S, uv).rgb;
    float3 c1 = tex2D(S, uv + float2(Texel.x * 1.5, 0)).rgb;
    float3 c2 = tex2D(S, uv - float2(Texel.x * 1.5, 0)).rgb;
    float3 c3 = tex2D(S, uv + float2(0, Texel.y * 1.5)).rgb;
    float3 c4 = tex2D(S, uv - float2(0, Texel.y * 1.5)).rgb;
    float3 c = c0 * 0.4 + (c1 + c2 + c3 + c4) * 0.15;   // лёгкое сглаживание — картинка не «рябит»

    float l = dot(c, float3(0.299, 0.587, 0.114));
    float v = (1.0 - exp(-l * Gain)) * 0.85;             // мягкое насыщение: не слепит

    float3 col = float3(0.42, 1.0, 0.55) * v;
    col = lerp(col, float3(v, v, v) * 0.92, v * v * 0.35);   // самые яркие места чуть светлее, без кислотности
    col += float3(0.0, 0.016, 0.007);                    // чёрный не абсолютный

    float2 d = uv - 0.5;
    float vig = saturate(1.0 - dot(d, d) * 1.3);
    col *= 0.4 + 0.6 * vig;

    float4 o;
    o.rgb = lerp(c0, col, Mix);
    o.a = 1.0;
    return o;
}

technique tec0
{
    pass P0 { PixelShader = compile ps_2_0 PS(); }
}
