// ВАРИАНТ ДЛЯ ОСТРОВА (client/island.lua): то же, что winter.fx, но текстура приходит параметром gTexture.
// Зимний мод: снег на горизонтальных поверхностях, трава и листва белеют, остальное — холодный приглушённый оттенок.
// Техника «full» (vs/ps 3.0): определяет «верх» поверхности по производным позиции в пикселе (нормали у карты GTA ненадёжны),
//   считает туман сама (цвет неба задаёт client/winter.lua).
// Техника «lite» (ps 2.0, для старых видеокарт): без нормалей, белеют только зелёные и очень светлые текстуры.
// MTA берёт первую подходящую для видеокарты технику.
float Brightness = 0.78;            // общая яркость зимы 0..1: снег и холодные тона умножаются на неё (меньше — темнее, не режет глаза)
float Amount = 1.0;                 // 0 — обычная карта, 1 — полная зима (плавный переход)
float FogStart = 220.0;
float FogEnd = 700.0;
float3 FogColor = float3(0.75, 0.78, 0.82);
float Night = 0.0;                  // 0 — день, 1 — глубокая ночь (client/nightlight.lua)
float NightLift = 0.6;              // сила подсветки тёмных мест ночью
float3 NightTint = float3(0.62, 0.72, 1.0);   // цвет лунного света
float DiffFloor = 0.5;              // нижний предел вертексного освещения: без него тёмные вертексные цвета (и модели без них) темнили текстуры

// Вертексный цвет COLOR0. Игра сама добавляет к нему окружающий свет, а в шейдере его нет, поэтому карта и оружие выходили темнее обычного.
// 1) нет вертексных цветов (альфа 0: оружие, объекты без «прелита») — считаем освещение белым и непрозрачным;
// 2) иначе поднимаем нижний предел до DiffFloor, чтобы тёмные места карты не чернели.
float4 SafeDiffuse(float4 d)
{
    float hasVC = step(0.004, d.a);
    float3 rgb = lerp(float3(1.0, 1.0, 1.0), DiffFloor + (1.0 - DiffFloor) * saturate(d.rgb), hasVC);
    return float4(rgb, lerp(1.0, d.a, hasVC));
}

// «Экранное» осветление вертексного освещения: чёрное становится лунно-синим, светлое почти не меняется.
// Текстура при этом сохраняется (в отличие от простого сложения), поэтому снег и земля не плоские.
float3 NightLight(float3 lit)
{
    float3 lift = saturate(NightTint * (Night * NightLift));
    return 1.0 - (1.0 - lit) * (1.0 - lift);
}

float4x4 gWorld : WORLD;
float4x4 gViewInverse : VIEWINVERSE;
float4x4 gWorldViewProjection : WORLDVIEWPROJECTION;
texture gTexture;                   // текстура острова задаётся из client/island.lua (подставленная текстура GTA)

sampler S0 = sampler_state
{
    Texture = (gTexture);
    MinFilter = Linear; MagFilter = Linear; MipFilter = Linear;
};

struct VSIn  { float4 Pos : POSITION; float2 Tex : TEXCOORD0; float4 Diff : COLOR0; };
struct VSOut { float4 Pos : POSITION; float2 Tex : TEXCOORD0; float4 Diff : COLOR0; float3 Wp : TEXCOORD1; };
struct PSIn  { float2 Tex : TEXCOORD0; float4 Diff : COLOR0; float3 Wp : TEXCOORD1; };

VSOut VS(VSIn i)
{
    VSOut o;
    o.Pos = mul(i.Pos, gWorldViewProjection);
    o.Tex = i.Tex;
    o.Diff = i.Diff;
    o.Wp = mul(i.Pos, gWorld).xyz;
    return o;
}

float4 PS(PSIn i) : COLOR0
{
    float4 tex = tex2D(S0, i.Tex);
    float lum = dot(tex.rgb, float3(0.299, 0.587, 0.114));

    float3 n = cross(ddx(i.Wp), ddy(i.Wp));
    n = n / max(length(n), 0.000001);
    float3 toCam = gViewInverse[3].xyz - i.Wp;
    if (dot(n, toCam) < 0.0) n = -n;                       // нормаль всегда смотрит на камеру: «низ» навесов снегом не покрывается

    float up = saturate((n.z - 0.4) / 0.35);               // насколько поверхность смотрит вверх
    float green = saturate((tex.g - max(tex.r, tex.b)) * 5.0);   // трава и листва
    float cover = saturate(max(up, green)) * (0.6 + 0.4 * saturate(lum * 2.5)) * Amount;   // на тёмном асфальте снега меньше

    float3 cold = lerp(tex.rgb, float3(lum, lum, lum) * float3(0.9, 0.96, 1.08), 0.4 * Amount);
    float3 snow = float3(0.78, 0.82, 0.89) * (0.82 + 0.12 * lum);

    float4 o = float4(lerp(cold, snow, cover) * lerp(1.0, Brightness, Amount), tex.a);
    float4 dif = SafeDiffuse(i.Diff);
    o.rgb *= NightLight(dif.rgb);
    o.a *= dif.a;

    // туман только для зимы: при Amount = 0 (шейдер нужен лишь для светлых ночей) карта остаётся как была
    float d = length(toCam);
    float f = saturate((d - FogStart) / max(1.0, FogEnd - FogStart));
    o.rgb = lerp(o.rgb, FogColor, f * f * Amount);
    return o;
}

float4 PSLite(float2 uv : TEXCOORD0, float4 diff : COLOR0) : COLOR0
{
    float4 tex = tex2D(S0, uv);
    float lum = dot(tex.rgb, float3(0.299, 0.587, 0.114));
    float green = saturate((tex.g - max(tex.r, tex.b)) * 5.0);
    float cover = saturate(green + saturate((lum - 0.55) * 2.0) * 0.6) * Amount;
    float3 cold = lerp(tex.rgb, float3(lum, lum, lum) * float3(0.9, 0.96, 1.08), 0.4 * Amount);
    float3 snow = float3(0.78, 0.82, 0.89) * (0.82 + 0.12 * lum);
    float4 dif = SafeDiffuse(diff);
    return float4(lerp(cold, snow, cover) * lerp(1.0, Brightness, Amount) * NightLight(dif.rgb), tex.a * dif.a);
}

technique full
{
    pass P0
    {
        VertexShader = compile vs_3_0 VS();
        PixelShader = compile ps_3_0 PS();
    }
}

technique lite
{
    pass P0
    {
        PixelShader = compile ps_2_0 PSLite();
    }
}
