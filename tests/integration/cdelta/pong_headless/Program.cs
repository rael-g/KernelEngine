using CDelta;
using KernelEngine;
using KernelEngine.Sdk;
using Std;

internal struct FrameSample
{
    public bool Menu;
    public bool Match;
    public int Sounds;
    public int Left;
    public int Right;
}

[InlineArray(4096)]
internal struct FrameSamples
{
    public FrameSample Element;
}

internal static unsafe class Program
{
    const int PathCapacity = 4096;
    const int MenuShownFirst = 25;
    const int MenuShownLast = 29;
    const int MatchShownFirst = 40;
    const int MatchShownLast = 60;
    const int ServeFrame = 90;
    const int GoalFirst = 92;
    const int GoalLast = 250;
    const int SoundSpawnSlack = 3;
    const int SoundGoneFirst = 12;
    const int SoundGoneLast = 30;
    const int MenuReturnFirst = 265;
    const int MenuReturnLast = 280;
    const int ExitFirst = 341;
    const int ExitLast = 345;

    public static FrameSamples s_samples;
    public static uint s_framesSeen;
    public static int s_leftNow;
    public static int s_rightNow;
    public static int s_scoresSeen;
    public static uint s_matchComponent;
    public static int s_failures;
    public static PartSlots2 s_slots;
    public static Ke.ke_part s_part;

    static void Die(byte* what, Ke.ke_result result)
    {
        C.fprintf(C.stderr, "%s failed with result code 0x%08x\n", __arglist(what, (uint)result));
        C.exit(1);
    }

    static void Check(byte* what, Ke.ke_result result)
    {
        if (result != Ke.ke_result.KE_OK) Die(what, result);
    }

    static void PrintLog(void* ctx, Ke.ke_log_level level, byte* scope, byte* message)
    {
        C.fprintf(C.stderr, "[%s] (%d): %s\n", __arglist(scope, (int)level, message));
    }

    static void PrintFailure(void* ctx, Ke.ke_assembly_failure failure, byte* instance, byte* name, byte* detail)
    {
        C.fprintf(C.stderr, "unresolved (%d): %s %s: %s\n", __arglist((int)failure, instance != null ? instance : "-", name != null ? name : "-", detail));
    }

    static void PongRelease(void* instance)
    {
    }

    static Ke.ke_result PongCreate(void* userData, Ke.ke_part_bound* slots, Ke.ke_settings* settings, Ke.ke_owner* output)
    {
        Ke.ke_result made = Pong.Register((Ke.ke_node_types*)slots[0].instances[0], (Ke.ke_physics_2d*)slots[1].instances[0]);
        if (made == Ke.ke_result.KE_OK) *output = new Ke.ke_owner { @ref = Pong.State(), destroy = &PongRelease };
        return made;
    }

    static ulong FindNode(Ke.ke_node_ctx* ctx, ulong parent, byte* name)
    {
        ulong found = ctx->child(ctx, parent, name);
        for (ulong c = ctx->first_child(ctx, parent); found == 0 && c != 0; c = ctx->next_sibling(ctx, c))
            found = FindNode(ctx, c, name);
        return found;
    }

    static Ke.ke_result ProbeOn(Ke.ke_node_ctx* ctx, void* userData)
    {
        Ke.ke_node_cursor cursor = default;
        while (ctx->next(ctx, &cursor))
        {
            s_scoresSeen++;
        }
        return Ke.ke_result.KE_OK;
    }

    static Ke.ke_result ProbeUpdate(Ke.ke_node_ctx* ctx, void* userData, float dt)
    {
        Ke.ke_node_cursor cursor = default;
        while (ctx->next(ctx, &cursor))
        {
            if (s_framesSeen >= 4096) return Ke.ke_result.KE_OK;
            FrameSample* sample = (FrameSample*)Unsafe.AsPointer(ref s_samples[(int)s_framesSeen++]);
            ulong root = ctx->parent(ctx, cursor.self);
            sample->Menu = FindNode(ctx, root, "Controller") != 0;
            ulong match = FindNode(ctx, root, "Match");
            sample->Match = match != 0;
            sample->Sounds = match != 0 && ctx->child(ctx, match, "Sound") != 0 ? 1 : 0;
            if (match != 0)
            {
                var scored = (Match*)ctx->part(ctx, match, s_matchComponent, (nuint)sizeof(Match));
                if (scored != null)
                {
                    s_leftNow = scored->Left;
                    s_rightNow = scored->Right;
                }
            }
            sample->Left = s_leftNow;
            sample->Right = s_rightNow;
        }
        return Ke.ke_result.KE_OK;
    }

    static void Check(byte* what, Result<Void, ResultError> result)
    {
        if (!result.TryGet(out _, out ResultError error)) Die(what, (Ke.ke_result)error);
    }

    static void Check<T>(byte* what, Result<T, ResultError> result, T* output) where T : unmanaged
    {
        if (!result.TryGet(out T value, out ResultError error)) Die(what, (Ke.ke_result)error);
        *output = value;
    }

    static void AddParts(IAssembly assembly, Ke.ke_part* all, nuint count)
    {
        Ke.ke_assembly* raw = AssemblyBridge.RawTable(assembly);
        for (nuint i = 0; i < count; i++) Check("add_part", raw->add_part(raw, &all[i]));
    }

    static void AddTemplate(IAssembly a, delegate*<Ke.ke_composition_handle*, Ke.ke_result> create)
    {
        Ke.ke_composition_handle handle = default;
        Check("template", create(&handle));
        Check("compose", handle.Ref().Compose(a));
        handle.Dispose();
    }

    static void Compose(IAssembly a)
    {
        nuint count = 0;
        count = 0;
        AddParts(a, Ke.ke_job_system_enki_parts(&count), count);
        count = 0;
        AddParts(a, Ke.ke_async_enki_parts(&count), count);
        count = 0;
        AddParts(a, Ke.ke_io_std_parts(&count), count);
        count = 0;
        AddParts(a, Ke.ke_input_default_parts(&count), count);
        count = 0;
        AddParts(a, Ke.ke_ecs_flecs_parts(&count), count);
        count = 0;
        AddParts(a, Ke.ke_schedule_parts(&count), count);
        count = 0;
        AddParts(a, Ke.ke_scheduler_parts(&count), count);
        count = 0;
        AddParts(a, Ke.ke_framework_parts(&count), count);
        count = 0;
        AddParts(a, Ke.ke_physics_2d_box2d_parts(&count), count);
        count = 0;
        AddParts(a, Ke.ke_physics_body2d_parts(&count), count);
        count = 0;
        AddParts(a, Ke.ke_render_scene_parts(&count), count);
        count = 0;
        AddParts(a, Ke.ke_render_ui_parts(&count), count);
        count = 0;
        AddParts(a, Ke.ke_audio_module_parts(&count), count);
        count = 0;
        AddParts(a, Ke.ke_audio_miniaudio_parts(&count), count);
        count = 0;
        AddParts(a, Ke.ke_runner_headless_parts(&count), count);
        s_slots[0] = new Ke.ke_part_slot { name = "node_types", contract = "ke_node_types", cardinality = Ke.ke_part_cardinality.KE_PART_CARDINALITY_ONE };
        s_slots[1] = new Ke.ke_part_slot { name = "physics", contract = "ke_physics_2d", cardinality = Ke.ke_part_cardinality.KE_PART_CARDINALITY_ONE };
        s_part = new Ke.ke_part { name = "pong_nodes", slots = (Ke.ke_part_slot*)Unsafe.AsPointer(ref s_slots), slot_count = 2, create = &PongCreate };
        Ke.ke_assembly* raw = AssemblyBridge.RawTable(a);
        Check("add_part", raw->add_part(raw, (Ke.ke_part*)Unsafe.AsPointer(ref s_part)));

        AddTemplate(a, &Ke.ke_composition_template_runtime_create);
        AddTemplate(a, &Ke.ke_composition_template_audio_create);
        AddTemplate(a, &Ke.ke_composition_template_physics2d_create);
        Check("add_instance", a.AddInstance("pong_nodes", "pong_nodes", null));
        Check("add_instance", a.AddInstance("runner", "runner_headless", "runner"));
    }

    static void* InstanceOf(IAssembly assembly, byte* name, byte* contract)
    {
        Ke.ke_assembly* a = AssemblyBridge.RawTable(assembly);
        void* instance = null;
        Check(name, a->get(a, name, contract, &instance));
        return instance;
    }

    static void SpawnProbe(IAssembly a)
    {
        INodeTypes nodes = NodeTypesBridge.FromRaw(InstanceOf(a, "node_types", "ke_node_types"));
        Ke.ke_node_types* types = NodeTypesBridge.RawTable(nodes);
        ISchedule preUpdate = ScheduleBridge.FromRaw(InstanceOf(a, "pre_update", "ke_schedule"));
        uint scoreChanged = Pong.State()->ScoreChanged;
        Ke.ke_node_handler* handlers = stackalloc Ke.ke_node_handler[2];
        handlers[0] = new Ke.ke_node_handler { @event = "pong.score_changed", on = &ProbeOn, size = (nuint)sizeof(ScoreChanged) };
        handlers[1] = default;
        var probe = new Ke.ke_node_type_desc { name = "test.probe", handlers = handlers, update = &ProbeUpdate };
        uint matchComponent = 0;
        Check("match component", types->find_component(types, "pong.match", &matchComponent));
        s_matchComponent = matchComponent;
        uint type = (uint)KernelEngine.Api.ComponentInvalid;
        Check("register the probe", types->register_type(types, &probe, &type));
        ulong node = default;
        Check("spawn the probe", nodes.Spawn(preUpdate.Commands(), type, "Probe", default, default).TryGet(out node, out ResultError spawnError) ? Ke.ke_result.KE_OK : (Ke.ke_result)spawnError);
    }

    static void Expect(bool ok, byte* what, uint first, uint last)
    {
        if (ok) return;
        C.fprintf(C.stderr, "FAILED: %s (expected within frames %u..%u)\n", __arglist(what, first, last));
        s_failures++;
    }

    static bool InMenu(FrameSample* s) => s->Menu && !s->Match;
    static bool InMatch(FrameSample* s) => s->Match && !s->Menu;
    static bool Unscored(FrameSample* s) => s->Left == 0 && s->Right == 0;

    static bool Always(uint first, uint last, delegate*<FrameSample*, bool> holds)
    {
        if (last >= s_framesSeen) return false;
        for (uint f = first; f <= last; ++f)
            if (!holds((FrameSample*)Unsafe.AsPointer(ref s_samples[(int)f]))) return false;
        return true;
    }

    static uint FirstFrameScored()
    {
        for (uint f = ServeFrame; f < s_framesSeen; ++f)
            if (s_samples[(int)f].Left + s_samples[(int)f].Right > 0) return f;
        return s_framesSeen;
    }

    static int Verify(long frameBudget)
    {
        Expect(Always(MenuShownFirst, MenuShownLast, &InMenu), "the menu is shown before Launch", MenuShownFirst, MenuShownLast);
        Expect(Always(MatchShownFirst, MatchShownLast, &InMatch), "Launch leaves the menu for the match", MatchShownFirst, MatchShownLast);
        Expect(Always(MatchShownFirst, ServeFrame - 1, &Unscored), "the match starts at 0-0", MatchShownFirst, ServeFrame - 1);

        uint goal = FirstFrameScored();
        Expect(goal >= GoalFirst && goal <= GoalLast, "a goal changes the score after the serve", GoalFirst, GoalLast);
        bool sound = false;
        for (uint f = goal; f < s_framesSeen && f <= goal + SoundSpawnSlack; ++f) sound = sound || s_samples[(int)f].Sounds > 0;
        Expect(sound, "the goal's sound node spawns", goal, goal + SoundSpawnSlack);
        bool gone = goal + SoundGoneLast < s_framesSeen;
        for (uint f = goal + SoundGoneFirst; gone && f <= goal + SoundGoneLast; ++f) gone = s_samples[(int)f].Sounds == 0;
        Expect(gone, "the goal's sound node is gone once its sound ends", goal + SoundGoneFirst, goal + SoundGoneLast);
        Expect(s_scoresSeen == 1 && s_leftNow + s_rightNow == 1, "exactly one goal is scored before Quit", GoalFirst, MenuReturnFirst);

        Expect(Always(MenuReturnFirst, MenuReturnLast, &InMenu), "Quit returns from the match to the menu", MenuReturnFirst, MenuReturnLast);
        Expect(s_framesSeen >= ExitFirst && s_framesSeen <= ExitLast && (long)s_framesSeen < frameBudget, "a second Quit exits before the frame budget", ExitFirst, ExitLast);

        if (s_failures != 0)
        {
            C.fprintf(C.stderr, "frames seen %u\n", __arglist(s_framesSeen));
            return 1;
        }
        C.printf("pong headless: %u frames of a budget of %lld, score %d-%d\n", __arglist(s_framesSeen, frameBudget, s_leftNow, s_rightNow));
        return 0;
    }

    static int Main()
    {
        byte* projectDir = stackalloc byte[PathCapacity];
        byte* projectFile = stackalloc byte[PathCapacity + 16];
        if (Ke.ke_sdk_beside_executable(projectDir, PathCapacity, "cdelta_pong_headless_project") == 0) Die("finding the project", Ke.ke_result.KE_RESULT_NOT_FOUND);
        C.snprintf(projectFile, PathCapacity + 16, "%s/Project", __arglist(projectDir));

        Ke.ke_file_system_handle files = default;
        Check("file system", Api.FileSystemStdCreate(new CString { Pointer = projectDir }), &files);
        Ke.ke_configuration_handle configuration = default;
        Check("configuration", Ke.ke_configuration_create(&configuration));
        Ke.ke_configuration_source_handle source = default;
        Check("configuration source", Api.ConfigurationTomlCreate(files.Ref()), &source);
        Check("loading the project", source.Ref().Load(configuration.Ref(), new CString { Pointer = projectFile }));

        Ke.ke_assembly_handle assembly = default;
        Check("assembly", Api.AssemblyDefaultCreate(configuration.Ref()), &assembly);
        IAssembly a = assembly.Ref();
        Ke.ke_assembly* raw = assembly.@ref;
        Check("route_log", raw->route_log(raw, &PrintLog, null));
        Check("add_external", raw->add_external(raw, "file_system", "ke_file_system", files.@ref));
        Compose(a);
        Check("resolve", raw->resolve(raw, &PrintFailure, null));
        Result<Void, ResultError> advanced = a.Advance();
        while (!advanced.TryGet(out _, out ResultError pending) && pending == ResultError.Pending) advanced = a.Advance();
        Check("advance", advanced);

        SpawnProbe(a);
        long frameBudget = configuration.Ref().GetInt("runner", "frames", 0);
        IRunner runner = RunnerBridge.FromRaw(InstanceOf(a, "runner", "ke_runner"));
        Result<Void, ResultError> ran = runner.Run();

        assembly.Dispose();
        source.Dispose();
        configuration.Dispose();
        files.Dispose();

        Check("run", ran);
        return Verify(frameBudget);
    }
}
