using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Render;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Render.Native;

public unsafe partial struct ke_render_assets
{
    public void* handle;

    [NativeTypeName("ke_result (*)(struct ke_render_assets *, const char *, ke_texture_handle *)")]
    public delegate* unmanaged[Cdecl]<ke_render_assets*, sbyte*, global::Karnix.Render.TextureHandle*, Karnix.Result.Native.Result> resolve_texture;

    [NativeTypeName("ke_result (*)(struct ke_render_assets *, const char *, ke_mesh_handle *)")]
    public delegate* unmanaged[Cdecl]<ke_render_assets*, sbyte*, global::Karnix.Render.MeshHandle*, Karnix.Result.Native.Result> resolve_mesh;

    [NativeTypeName("ke_result (*)(struct ke_render_assets *, const char *, ke_material_handle *)")]
    public delegate* unmanaged[Cdecl]<ke_render_assets*, sbyte*, global::Karnix.Render.MaterialHandle*, Karnix.Result.Native.Result> resolve_material;
}
