using System.Numerics;

using global::Karnix.Common;
using global::Karnix.Ecs;
using global::Karnix.Framework.Nodes;

using Karnix.Asset.Native;
using Karnix.Ecs.Native;
using Karnix.Framework.Native;
using Karnix.Io.Native;
using Karnix.Job.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;
using Karnix.Schedule.Native;
using Karnix.Scheduler.Native;
using Karnix.Settings.Native;

namespace Karnix.Framework.Nodes.Native;

public unsafe partial struct ke_scene_files
{
    public void* handle;

    [NativeTypeName("ke_result (*)(struct ke_scene_files *, const char *, ke_entity, ke_ecs_commands *, ke_entity *)")]
    public delegate* unmanaged[Cdecl]<ke_scene_files*, sbyte*, global::Karnix.Ecs.Entity, Karnix.Ecs.Native.ke_ecs_commands*, global::Karnix.Ecs.Entity*, Karnix.Result.Native.Result> instantiate;

    [NativeTypeName("ke_result (*)(struct ke_scene_files *, ke_ecs_commands *, const char *, ke_entity *)")]
    public delegate* unmanaged[Cdecl]<ke_scene_files*, Karnix.Ecs.Native.ke_ecs_commands*, sbyte*, global::Karnix.Ecs.Entity*, Karnix.Result.Native.Result> open;
}
