// Тепловизор: спокойная палитра (тёмно-синий → фиолетовый → янтарный → светло-жёлтый) без шума и ярких вспышек.
// Живые существа дополнительно подсвечиваются в client/vision.lua.
texture ScreenTex;
float2 Texel = float2(0.0005, 0.0009);
float Gain = 5.0;
float Mix = 1.0;

sampler2D S = sampler_state
{
    Texture = (ScreenTex);
    AddressU = Clamp; AddressV = Clamp;
    MinFilter = Linear; MagFilter = Linear;
};

float3 Palette(float t)
{
    t = saturate(t);
    float3 p0 = float3(0.02, 0.03, 0.11);
    float3 p1 = float3(0.20, 0.07, 0.40);
    float3 p2 = float3(0.62, 0.14, 0.36);
    float3 p3 = float3(0.90, 0.46, 0.14);
    float3 p4 = float3(0.96, 0.86, 0.56);
    float3 r = lerp(p0, p1, saturate(t * 4.0));
    r = lerp(r, p2, saturate(t * 4.0 - 1.0));
    r = lerp(r, p3, saturate(t * 4.0 - 2.0));
    r = lerp(r, p4, saturate(t * 4.0 - 3.0));
    return r;
}

float4 PS(float2 uv : TEXCOORD0, float4 diff : COLOR0) : COLOR0
{
    float3 w = float3(0.299, 0.587, 0.114);
    float3 c0 = tex2D(S, uv).rgb;
    float3 c1 = tex2D(S, uv + float2(Texel.x * 1.5, 0)).rgb;
    float3 c2 = tex2D(S, uv - float2(Texel.x * 1.5, 0)).rgb;
    float3 c3 = tex2D(S, uv + float2(0, Texel.y * 1.5)).rgb;
    float3 c4 = tex2D(S, uv - float2(0, Texel.y * 1.5)).rgb;
    float l = dot(c0 * 0.4 + (c1 + c2 + c3 + c4) * 0.15, w);

    float edge = abs(dot(c1 - c2, w)) + abs(dot(c3 - c4, w));   // контуры предметов, чтобы в темноте был виден рельеф
    float t = (1.0 - exp(-l * Gain)) * 0.8 + saturate(edge * 2.5) * 0.2;

    float3 col = Palette(t) * 0.92;

    float2 d = uv - 0.5;
    float vig = saturate(1.0 - dot(d, d) * 1.2);
    col *= 0.45 + 0.55 * vig;

    // игроки (client/shaders/thermalbody.fx) — чистый красный: палитрой не перекрашиваем, оставляем яркими
    float body = saturate((c0.r - c0.g - 0.45) * 5.0) * saturate((c0.r - 0.7) * 10.0);
    col = lerp(col, saturate(c0 * 1.08), body);

    float4 o;
    o.rgb = lerp(c0, col, Mix);
    o.a = 1.0;
    return o;
}

technique tec0
{
    pass P0 { PixelShader = compile ps_2_0 PS(); }
}
