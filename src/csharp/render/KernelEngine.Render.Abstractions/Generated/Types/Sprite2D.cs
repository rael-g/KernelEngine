using System.Numerics;

using global::KernelEngine.Ecs;

namespace KernelEngine.Render;

public unsafe partial struct Sprite2D
{
    public sbyte* Texture;
    public System.Numerics.Vector4 Region;
    public System.Numerics.Vector2 Size;
    public System.Numerics.Vector2 Pivot;
    public byte FlipH;
    public byte FlipV;
    public System.Numerics.Vector4 Color;
    public AlphaMode AlphaMode;

    public float AlphaCutoff;
    public TextureHandle TextureHandle;
    public byte Attached;
}
