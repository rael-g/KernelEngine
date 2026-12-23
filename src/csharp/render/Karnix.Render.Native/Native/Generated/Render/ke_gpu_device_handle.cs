using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Render;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Render.Native;

public unsafe partial struct ke_gpu_device_handle
{
    public ke_gpu_device* @ref;

    [NativeTypeName("void (*)(ke_gpu_device *)")]
    public delegate* unmanaged[Cdecl]<ke_gpu_device*, void> destroy;
}
