using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Render;

public partial struct GpuBindGroupEntry
{
    public uint Binding;
    public GpuBindingType Type;
    public ulong Buffer;
    public ulong BufferOffset;
    public ulong BufferSize;
    public ulong TextureView;
    public ulong Sampler;
}
