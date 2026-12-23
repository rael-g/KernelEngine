using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Render;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Render.Native;

public unsafe partial struct GpuVertexBufferLayout
{
    [NativeTypeName("uint64_t")]
    public ulong Stride;

    [NativeTypeName("ke_gpu_vertex_step_mode")]
    public global::Karnix.Render.GpuVertexStepMode StepMode;

    [NativeTypeName("uint32_t")]
    public uint AttributeCount;

    [NativeTypeName("const ke_gpu_vertex_attribute *")]
    public global::Karnix.Render.GpuVertexAttribute* Attributes;
}
