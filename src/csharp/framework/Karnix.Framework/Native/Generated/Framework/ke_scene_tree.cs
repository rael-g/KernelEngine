using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Input;
using global::Karnix.Logger;

using Karnix.Asset.Native;
using Karnix.Ecs.Native;
using Karnix.Input.Native;
using Karnix.Io.Native;
using Karnix.Part.Native;
using Karnix.Render.Native;
using Karnix.Result.Native;
using Karnix.Schedule.Native;
using Karnix.Settings.Native;
using Karnix.Text.Native;

namespace Karnix.Framework.Native;

public unsafe partial struct ke_scene_tree
{
    public void* handle;

    [NativeTypeName("ke_entity (*)(struct ke_scene_tree *)")]
    public delegate* unmanaged[Cdecl]<ke_scene_tree*, global::Karnix.Ecs.Entity> root;

    [NativeTypeName("ke_result (*)(struct ke_scene_tree *, const char *, ke_entity, ke_entity *)")]
    public delegate* unmanaged[Cdecl]<ke_scene_tree*, sbyte*, global::Karnix.Ecs.Entity, global::Karnix.Ecs.Entity*, Karnix.Result.Native.Result> create_node;

    [NativeTypeName("ke_result (*)(struct ke_scene_tree *, const char *, ke_entity, ke_ecs_commands *, ke_entity *)")]
    public delegate* unmanaged[Cdecl]<ke_scene_tree*, sbyte*, global::Karnix.Ecs.Entity, Karnix.Ecs.Native.ke_ecs_commands*, global::Karnix.Ecs.Entity*, Karnix.Result.Native.Result> create_node_deferred;

    [NativeTypeName("ke_result (*)(struct ke_scene_tree *, ke_entity)")]
    public delegate* unmanaged[Cdecl]<ke_scene_tree*, global::Karnix.Ecs.Entity, Karnix.Result.Native.Result> destroy_node;

    [NativeTypeName("ke_result (*)(struct ke_scene_tree *, ke_entity, ke_ecs_commands *)")]
    public delegate* unmanaged[Cdecl]<ke_scene_tree*, global::Karnix.Ecs.Entity, Karnix.Ecs.Native.ke_ecs_commands*, Karnix.Result.Native.Result> destroy_node_deferred;

    [NativeTypeName("ke_result (*)(struct ke_scene_tree *)")]
    public delegate* unmanaged[Cdecl]<ke_scene_tree*, Karnix.Result.Native.Result> destroy_all;

    [NativeTypeName("ke_entity (*)(struct ke_scene_tree *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_scene_tree*, sbyte*, global::Karnix.Ecs.Entity> find_node;

    [NativeTypeName("ke_entity (*)(struct ke_scene_tree *, ke_entity)")]
    public delegate* unmanaged[Cdecl]<ke_scene_tree*, global::Karnix.Ecs.Entity, global::Karnix.Ecs.Entity> parent;

    [NativeTypeName("ke_entity (*)(struct ke_scene_tree *, ke_entity)")]
    public delegate* unmanaged[Cdecl]<ke_scene_tree*, global::Karnix.Ecs.Entity, global::Karnix.Ecs.Entity> first_child;

    [NativeTypeName("ke_entity (*)(struct ke_scene_tree *, ke_entity)")]
    public delegate* unmanaged[Cdecl]<ke_scene_tree*, global::Karnix.Ecs.Entity, global::Karnix.Ecs.Entity> next_sibling;

    [NativeTypeName("void (*)(struct ke_scene_tree *)")]
    public delegate* unmanaged[Cdecl]<ke_scene_tree*, void> propagate_transforms;

    [NativeTypeName("uint32_t (*)(struct ke_scene_tree *, ke_entity *, uint32_t)")]
    public delegate* unmanaged[Cdecl]<ke_scene_tree*, global::Karnix.Ecs.Entity*, uint, uint> children_first;

    [NativeTypeName("uint64_t (*)(struct ke_scene_tree *)")]
    public delegate* unmanaged[Cdecl]<ke_scene_tree*, ulong> hierarchy_generation;
}
