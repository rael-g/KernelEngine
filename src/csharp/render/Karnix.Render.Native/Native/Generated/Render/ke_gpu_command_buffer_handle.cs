using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Render;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Render.Native;

public unsafe partial struct ke_gpu_command_buffer_handle
{
    [NativeTypeName("ke_gpu_command_buffer *")]
    public GpuCommandBuffer* @ref;

    [NativeTypeName("void (*)(ke_gpu_command_buffer *)")]
    public delegate* unmanaged[Cdecl]<GpuCommandBuffer*, void> destroy;
}
