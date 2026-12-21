// Прячет текстуру: ничего не рисует и не пишет глубину (кусты client/mapping.lua → setBushTextures)
technique Hide
{
    pass P0
    {
        AlphaBlendEnable = true;
        SrcBlend = Zero;
        DestBlend = One;
        ZWriteEnable = false;
    }
}
