using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Render;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Render.Native;

public unsafe partial struct ke_gpu_render_target_handle
{
    public ke_gpu_render_target* @ref;

    [NativeTypeName("void (*)(ke_gpu_render_target *)")]
    public delegate* unmanaged[Cdecl]<ke_gpu_render_target*, void> destroy;
}
