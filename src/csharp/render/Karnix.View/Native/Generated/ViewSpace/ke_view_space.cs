using System.Numerics;

using global::Karnix.Logger;
using global::Karnix.Render;

using Karnix.Common.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;

namespace Karnix.View.Native;

public unsafe partial struct ke_view_space
{
    public void* handle;

    [NativeTypeName("float (*)(struct ke_view_space *)")]
    public delegate* unmanaged[Cdecl]<ke_view_space*, float> depth_from_view_z;

    [NativeTypeName("void (*)(struct ke_view_space *, const ke_vec3 *, const ke_vec3 *, const ke_vec3 *, ke_mat4 *)")]
    public delegate* unmanaged[Cdecl]<ke_view_space*, System.Numerics.Vector3*, System.Numerics.Vector3*, System.Numerics.Vector3*, System.Numerics.Matrix4x4*, void> look_to;

    [NativeTypeName("void (*)(struct ke_view_space *, const ke_vec3 *, const ke_vec3 *, const ke_vec3 *, ke_mat4 *)")]
    public delegate* unmanaged[Cdecl]<ke_view_space*, System.Numerics.Vector3*, System.Numerics.Vector3*, System.Numerics.Vector3*, System.Numerics.Matrix4x4*, void> look_at;

    [NativeTypeName("void (*)(struct ke_view_space *, const ke_mat4 *, ke_mat4 *)")]
    public delegate* unmanaged[Cdecl]<ke_view_space*, System.Numerics.Matrix4x4*, System.Numerics.Matrix4x4*, void> view_from_transform;

    [NativeTypeName("void (*)(struct ke_view_space *, float, float, float, float, const ke_ndc_convention *, ke_mat4 *)")]
    public delegate* unmanaged[Cdecl]<ke_view_space*, float, float, float, float, global::Karnix.Render.NdcConvention*, System.Numerics.Matrix4x4*, void> perspective;

    [NativeTypeName("void (*)(struct ke_view_space *, float, float, float, float, const ke_ndc_convention *, ke_mat4 *)")]
    public delegate* unmanaged[Cdecl]<ke_view_space*, float, float, float, float, global::Karnix.Render.NdcConvention*, System.Numerics.Matrix4x4*, void> orthographic;
}
