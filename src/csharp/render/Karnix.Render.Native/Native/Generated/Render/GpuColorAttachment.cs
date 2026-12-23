using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Render;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Render.Native;

public partial struct GpuColorAttachment
{
    [NativeTypeName("ke_gpu_texture_view")]
    public ulong View;

    [NativeTypeName("ke_gpu_load_op")]
    public global::Karnix.Render.GpuLoadOp LoadOp;

    [NativeTypeName("ke_gpu_store_op")]
    public global::Karnix.Render.GpuStoreOp StoreOp;

    [NativeTypeName("ke_gpu_clear_value")]
    public GpuClearValue ClearValue;
}
