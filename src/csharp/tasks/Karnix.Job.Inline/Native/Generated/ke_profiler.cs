using System.Numerics;

using global::Karnix.Logger;

using Karnix.Job.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;
using Karnix.Settings.Native;

namespace Karnix.Job.Inline.Native;

public unsafe partial struct ke_profiler
{
    public void* handle;

    [NativeTypeName("ke_result (*)(struct ke_profiler *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_profiler*, sbyte*, Karnix.Result.Native.Result> zone_begin;

    [NativeTypeName("ke_result (*)(struct ke_profiler *)")]
    public delegate* unmanaged[Cdecl]<ke_profiler*, Karnix.Result.Native.Result> zone_end;

    [NativeTypeName("ke_result (*)(struct ke_profiler *)")]
    public delegate* unmanaged[Cdecl]<ke_profiler*, Karnix.Result.Native.Result> frame_mark;

    [NativeTypeName("ke_result (*)(struct ke_profiler *, const char *, double)")]
    public delegate* unmanaged[Cdecl]<ke_profiler*, sbyte*, double, Karnix.Result.Native.Result> plot;

    [NativeTypeName("ke_result (*)(struct ke_profiler *, const char *, double)")]
    public delegate* unmanaged[Cdecl]<ke_profiler*, sbyte*, double, Karnix.Result.Native.Result> duration;
}
