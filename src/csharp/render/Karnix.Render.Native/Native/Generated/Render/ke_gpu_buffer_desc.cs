using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Render;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Render.Native;

public unsafe partial struct ke_gpu_buffer_desc
{
    [NativeTypeName("const char *")]
    public sbyte* label;

    [NativeTypeName("const void *")]
    public void* initial_data;

    [NativeTypeName("size_t")]
    public nuint size;

    [NativeTypeName("ke_gpu_buffer_usage")]
    public uint usage;

    public bool mapped_at_creation;
}
