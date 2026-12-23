using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Render;

public partial struct GpuBindGroupLayoutEntry
{
    public uint Binding;
    public uint Visibility;
    public GpuBindingType Type;

    public bool HasDynamicOffset;
    public GpuTextureDimension ViewDimension;
}
