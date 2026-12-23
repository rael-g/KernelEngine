using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Render;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Render.Native;

public unsafe partial struct ke_render_resource_binder_handle
{
    public ke_render_resource_binder* @ref;

    [NativeTypeName("void (*)(ke_render_resource_binder *)")]
    public delegate* unmanaged[Cdecl]<ke_render_resource_binder*, void> destroy;
}
