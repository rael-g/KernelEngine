using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Render;

public partial struct GpuVertexAttribute
{
    public uint ShaderLocation;
    public GpuVertexFormat Format;
    public ulong Offset;
}
