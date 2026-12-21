// Подмена текстуры ящика с лутом на свою (client/textures/box.png)
texture gTexture;

technique TexReplace
{
    pass P0
    {
        Texture[0] = gTexture;
    }
}
