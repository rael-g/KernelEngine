using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Render;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Render.Native;

public unsafe partial struct ke_render_assets_handle
{
    public ke_render_assets* @ref;

    [NativeTypeName("void (*)(ke_render_assets *)")]
    public delegate* unmanaged[Cdecl]<ke_render_assets*, void> destroy;
}
