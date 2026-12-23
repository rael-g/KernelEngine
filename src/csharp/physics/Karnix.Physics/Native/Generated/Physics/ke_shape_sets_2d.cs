using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Physics;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Physics.Native;

public unsafe partial struct ke_shape_sets_2d
{
    public void* handle;

    [NativeTypeName("ke_result (*)(struct ke_shape_sets_2d *, const char *, const ke_shape_desc_2d *, uint32_t)")]
    public delegate* unmanaged[Cdecl]<ke_shape_sets_2d*, sbyte*, global::Karnix.Physics.ShapeDesc2d*, uint, Karnix.Result.Native.Result> create;

    [NativeTypeName("ke_result (*)(struct ke_shape_sets_2d *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_shape_sets_2d*, sbyte*, Karnix.Result.Native.Result> remove;
}
