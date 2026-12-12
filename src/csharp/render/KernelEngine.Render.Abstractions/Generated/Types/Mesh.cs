using System.Numerics;

using global::KernelEngine.Ecs;

namespace KernelEngine.Render;

public unsafe partial struct Mesh
{
    public MeshHandle Mesh;
    public MaterialHandle Material;
    public sbyte* Primitive;
    public System.Numerics.Vector4 BaseColor;

    public float Roughness;
    public AlphaMode AlphaMode;

    public float AlphaCutoff;

    public float Ior;

    public float DistortionStrength;
    public uint Layers;
}
