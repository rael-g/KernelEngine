using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Render;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Render.Native;

public unsafe partial struct ke_render_service
{
    public void* handle;

    [NativeTypeName("ke_result (*)(struct ke_render_service *, ke_gpu_texture_view *)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, ulong*, Karnix.Result.Native.Result> begin_frame;

    [NativeTypeName("void (*)(struct ke_render_service *)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, void> submit_uploads;

    [NativeTypeName("ke_result (*)(struct ke_render_service *)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, Karnix.Result.Native.Result> end_frame;

    [NativeTypeName("void (*)(struct ke_render_service *, ke_gpu_render_pass *, ke_gpu_texture_view, ke_gpu_texture_format)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, ke_gpu_render_pass*, ulong, global::Karnix.Render.GpuTextureFormat, void> blit;

    [NativeTypeName("ke_result (*)(struct ke_render_service *, const char *, const ke_mesh_vertex *, uint32_t, const uint16_t *, uint32_t, ke_mesh_handle *)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, sbyte*, global::Karnix.Render.MeshVertex*, uint, ushort*, uint, global::Karnix.Render.MeshHandle*, Karnix.Result.Native.Result> upload_mesh;

    [NativeTypeName("bool (*)(struct ke_render_service *, ke_mesh_handle, ke_gpu_buffer *, ke_gpu_buffer *, uint32_t *)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, global::Karnix.Render.MeshHandle, ulong*, ulong*, uint*, bool> mesh_buffers;

    [NativeTypeName("ke_result (*)(struct ke_render_service *, const char *, uint32_t, uint32_t, const uint8_t *, size_t, ke_texture_handle *)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, sbyte*, uint, uint, byte*, nuint, global::Karnix.Render.TextureHandle*, Karnix.Result.Native.Result> upload_texture;

    [NativeTypeName("ke_result (*)(struct ke_render_service *, const char *, ke_vec4, float, float, ke_texture_handle, ke_texture_handle, ke_alpha_mode, float, float, float, const char *, ke_material_handle *)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, sbyte*, System.Numerics.Vector4, float, float, global::Karnix.Render.TextureHandle, global::Karnix.Render.TextureHandle, global::Karnix.Render.AlphaMode, float, float, float, sbyte*, global::Karnix.Render.MaterialHandle*, Karnix.Result.Native.Result> create_material;

    [NativeTypeName("ke_render_material_binding (*)(struct ke_render_service *, ke_material_handle)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, global::Karnix.Render.MaterialHandle, ulong> material_binding;

    [NativeTypeName("ke_alpha_mode (*)(struct ke_render_service *, ke_material_handle)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, global::Karnix.Render.MaterialHandle, global::Karnix.Render.AlphaMode> material_alpha_mode;

    [NativeTypeName("float (*)(struct ke_render_service *, ke_material_handle)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, global::Karnix.Render.MaterialHandle, float> material_alpha_cutoff;

    [NativeTypeName("ke_result (*)(struct ke_render_service *, const char *, uint32_t, const uint8_t *, size_t, ke_texture_handle *)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, sbyte*, uint, byte*, nuint, global::Karnix.Render.TextureHandle*, Karnix.Result.Native.Result> upload_cubemap;

    [NativeTypeName("ke_gpu_texture_view (*)(struct ke_render_service *, ke_texture_handle)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, global::Karnix.Render.TextureHandle, ulong> texture_view;

    [NativeTypeName("void (*)(struct ke_render_service *, uint32_t *, uint32_t *)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, uint*, uint*, void> backbuffer_size;

    [NativeTypeName("void (*)(struct ke_render_service *, ke_gpu_buffer, uint64_t, const void *, size_t)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, ulong, ulong, void*, nuint, void> upload;

    [NativeTypeName("ke_gpu_pipeline (*)(struct ke_render_service *, const ke_gpu_render_pipeline_desc *)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, ke_gpu_render_pipeline_desc*, ulong> get_or_create_pipeline;

    [NativeTypeName("const char *(*)(struct ke_render_service *, ke_material_handle)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, global::Karnix.Render.MaterialHandle, sbyte*> material_shader;

    [NativeTypeName("void (*)(struct ke_render_service *, ke_mesh_handle)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, global::Karnix.Render.MeshHandle, void> retain_mesh;

    [NativeTypeName("void (*)(struct ke_render_service *, ke_mesh_handle)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, global::Karnix.Render.MeshHandle, void> release_mesh;

    [NativeTypeName("void (*)(struct ke_render_service *, ke_texture_handle)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, global::Karnix.Render.TextureHandle, void> retain_texture;

    [NativeTypeName("void (*)(struct ke_render_service *, ke_texture_handle)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, global::Karnix.Render.TextureHandle, void> release_texture;

    [NativeTypeName("void (*)(struct ke_render_service *, ke_material_handle)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, global::Karnix.Render.MaterialHandle, void> retain_material;

    [NativeTypeName("void (*)(struct ke_render_service *, ke_material_handle)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, global::Karnix.Render.MaterialHandle, void> release_material;

    [NativeTypeName("bool (*)(struct ke_render_service *, const char *, ke_mesh_handle *)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, sbyte*, global::Karnix.Render.MeshHandle*, bool> try_get_mesh;

    [NativeTypeName("bool (*)(struct ke_render_service *, const char *, ke_texture_handle *)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, sbyte*, global::Karnix.Render.TextureHandle*, bool> try_get_texture;

    [NativeTypeName("bool (*)(struct ke_render_service *, const char *, ke_material_handle *)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, sbyte*, global::Karnix.Render.MaterialHandle*, bool> try_get_material;

    [NativeTypeName("ke_texture_handle (*)(struct ke_render_service *)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, global::Karnix.Render.TextureHandle> white_texture;

    [NativeTypeName("ke_result (*)(struct ke_render_service *, const char *, ke_gpu_shader_stage, ke_gpu_shader_module *)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, sbyte*, uint, ulong*, Karnix.Result.Native.Result> load_shader;

    [NativeTypeName("void (*)(struct ke_render_service *, const ke_render_frame_globals *)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, global::Karnix.Render.RenderFrameGlobals*, void> set_frame_globals;

    [NativeTypeName("const ke_render_frame_globals *(*)(struct ke_render_service *)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, global::Karnix.Render.RenderFrameGlobals*> frame_globals;

    [NativeTypeName("void (*)(struct ke_render_service *, const ke_render_lighting *)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, global::Karnix.Render.RenderLighting*, void> set_lighting;

    [NativeTypeName("const ke_render_lighting *(*)(struct ke_render_service *)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, global::Karnix.Render.RenderLighting*> lighting;

    [NativeTypeName("ke_render_resource_binder *(*)(struct ke_render_service *)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, ke_render_resource_binder*> resource_binder;

    [NativeTypeName("ke_gpu_texture_format (*)(struct ke_render_service *)")]
    public delegate* unmanaged[Cdecl]<ke_render_service*, global::Karnix.Render.GpuTextureFormat> backbuffer_format;
}
