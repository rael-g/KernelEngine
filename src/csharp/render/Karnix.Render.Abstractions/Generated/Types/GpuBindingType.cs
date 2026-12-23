using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Render;

public enum GpuBindingType : uint
{
    Buffer,
    Sampler,
    Texture,
    StorageBuffer,
    StorageTexture,
    ReadonlyStorageBuffer,
    DepthTexture,
}
