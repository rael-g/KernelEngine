using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Render;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Render.Native;

public unsafe partial struct ke_render_scene_resolve
{
    public void* handle;

    [NativeTypeName("const ke_render_scene_component_ids *(*)(struct ke_render_scene_resolve *)")]
    public delegate* unmanaged[Cdecl]<ke_render_scene_resolve*, global::Karnix.Render.RenderSceneComponentIds*> component_ids;

    [NativeTypeName("const ke_render_scene_component_ids *(*)(struct ke_render_scene_resolve *)")]
    public delegate* unmanaged[Cdecl]<ke_render_scene_resolve*, global::Karnix.Render.RenderSceneComponentIds*> render_component_ids;
}
