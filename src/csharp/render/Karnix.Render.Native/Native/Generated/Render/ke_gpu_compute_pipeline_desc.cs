using System.Numerics;
using System.Runtime.CompilerServices;

using global::Karnix.Ecs;
using global::Karnix.Render;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Render.Native;

public unsafe partial struct ke_gpu_compute_pipeline_desc
{
    [NativeTypeName("const char *")]
    public sbyte* label;

    [NativeTypeName("ke_gpu_shader_module")]
    public ulong compute_module;

    [NativeTypeName("const char *")]
    public sbyte* compute_entry;

    [NativeTypeName("ke_gpu_bind_group_layout[4]")]
    public _bind_group_layouts_e__FixedBuffer bind_group_layouts;

    [NativeTypeName("uint32_t")]
    public uint bind_group_layout_count;

    [InlineArray(4)]
    public partial struct _bind_group_layouts_e__FixedBuffer
    {
        public ulong e0;
    }
}
