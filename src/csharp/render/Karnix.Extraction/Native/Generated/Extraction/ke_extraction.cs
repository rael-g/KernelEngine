using System.Numerics;

using global::Karnix.Ecs;

using Karnix.Completion.Native;
using Karnix.Ecs.Native;
using Karnix.Result.Native;

namespace Karnix.Extraction.Native;

public unsafe partial struct ke_extraction
{
    public void* handle;

    [NativeTypeName("ke_result (*)(ke_extraction *, ke_component_id)")]
    public delegate* unmanaged[Cdecl]<ke_extraction*, global::Karnix.Ecs.ComponentId, Karnix.Result.Native.Result> sync_component;

    [NativeTypeName("ke_result (*)(ke_extraction *, ke_component_id, ke_component_id)")]
    public delegate* unmanaged[Cdecl]<ke_extraction*, global::Karnix.Ecs.ComponentId, global::Karnix.Ecs.ComponentId, Karnix.Result.Native.Result> extract_copy;

    [NativeTypeName("ke_result (*)(ke_extraction *, ke_component_id, ke_component_id, ke_component_id, ke_extraction_interpolate_fn, void *)")]
    public delegate* unmanaged[Cdecl]<ke_extraction*, global::Karnix.Ecs.ComponentId, global::Karnix.Ecs.ComponentId, global::Karnix.Ecs.ComponentId, delegate* unmanaged[Cdecl]<void*, void*, void*, float, void*, void>, void*, Karnix.Result.Native.Result> extract_interpolate;

    [NativeTypeName("ke_result (*)(ke_extraction *, ke_extraction_custom_fn, void *)")]
    public delegate* unmanaged[Cdecl]<ke_extraction*, delegate* unmanaged[Cdecl]<void*, ke_extraction*, Karnix.Ecs.Native.ke_ecs*, Karnix.Ecs.Native.ke_ecs*, Karnix.Result.Native.Result>, void*, Karnix.Result.Native.Result> extract_custom;

    [NativeTypeName("ke_result (*)(ke_extraction *, ke_entity, ke_entity *)")]
    public delegate* unmanaged[Cdecl]<ke_extraction*, global::Karnix.Ecs.Entity, global::Karnix.Ecs.Entity*, Karnix.Result.Native.Result> render_entity;

    [NativeTypeName("ke_result (*)(ke_extraction *, ke_entity, ke_entity *)")]
    public delegate* unmanaged[Cdecl]<ke_extraction*, global::Karnix.Ecs.Entity, global::Karnix.Ecs.Entity*, Karnix.Result.Native.Result> main_entity;

    [NativeTypeName("ke_result (*)(ke_extraction *, float)")]
    public delegate* unmanaged[Cdecl]<ke_extraction*, float, Karnix.Result.Native.Result> extract;

    [NativeTypeName("ke_result (*)(ke_extraction *, float, ke_completion **)")]
    public delegate* unmanaged[Cdecl]<ke_extraction*, float, Karnix.Completion.Native.ke_completion**, Karnix.Result.Native.Result> run;
}
