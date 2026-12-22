using System.Numerics;

using global::KernelEngine.Ecs;
using global::KernelEngine.Physics;

using KernelEngine.Common.Native;
using KernelEngine.Result.Native;

namespace KernelEngine.Physics.Native;

public unsafe partial struct ke_shape_sets_2d
{
    public void* handle;

    [NativeTypeName("ke_result (*)(struct ke_shape_sets_2d *, const char *, const ke_shape_desc_2d *, uint32_t)")]
    public delegate* unmanaged[Cdecl]<ke_shape_sets_2d*, sbyte*, global::KernelEngine.Physics.ShapeDesc2d*, uint, KernelEngine.Result.Native.Result> create;

    [NativeTypeName("ke_result (*)(struct ke_shape_sets_2d *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_shape_sets_2d*, sbyte*, KernelEngine.Result.Native.Result> remove;
}
