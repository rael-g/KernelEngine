using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Render;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Render.Native;

public unsafe partial struct ke_gpu_bind_group_desc
{
    [NativeTypeName("const char *")]
    public sbyte* label;

    [NativeTypeName("ke_gpu_bind_group_layout")]
    public ulong layout;

    [NativeTypeName("uint32_t")]
    public uint entry_count;

    [NativeTypeName("const ke_gpu_bind_group_entry *")]
    public global::Karnix.Render.GpuBindGroupEntry* entries;
}
