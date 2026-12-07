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
    public static int s_failures;
    public static Ke.ke_part_slot s_slot;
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

    static Ke.ke_result PongCreate(Ke.ke_part* self, Ke.ke_part_bound* slots, Ke.ke_settings* settings, Ke.ke_owner* output)
    {
        Ke.ke_result made = Pong.Register((Ke.ke_node_types*)slots[0].instances[0]);
        if (made == Ke.ke_result.KE_OK) *output = new Ke.ke_owner { @ref = Pong.State(), destroy = &PongRelease };
        return made;
    }

    static CULong FindNode(Ke.ke_node_ctx* ctx, CULong parent, byte* name)
    {
        CULong found = ctx->child(ctx, parent, name);
        for (CULong c = ctx->first_child(ctx, parent); found.Value == 0 && c.Value != 0; c = ctx->next_sibling(ctx, c))
            found = FindNode(ctx, c, name);
        return found;
    }

    static Ke.ke_result ProbeOn(Ke.ke_node_ctx* ctx, void* userData)
    {
        while (ctx->next(ctx))
        {
            var score = (ScoreChanged*)ctx->@event;
            s_leftNow = score->Left;
            s_rightNow = score->Right;
            s_scoresSeen++;
        }
        return Ke.ke_result.KE_OK;
    }

    static Ke.ke_result ProbeUpdate(Ke.ke_node_ctx* ctx, void* userData)
    {
        while (ctx->next(ctx))
        {
            if (s_framesSeen >= 4096) return Ke.ke_result.KE_OK;
            FrameSample* sample = (FrameSample*)Unsafe.AsPointer(ref s_samples[(int)s_framesSeen++]);
            CULong root = ctx->parent(ctx, ctx->self);
            sample->Menu = FindNode(ctx, root, "Controller").Value != 0;
            CULong match = FindNode(ctx, root, "Match");
            sample->Match = match.Value != 0;
            sample->Sounds = match.Value != 0 && ctx->child(ctx, match, "Sound").Value != 0 ? 1 : 0;
            sample->Left = s_leftNow;
            sample->Right = s_rightNow;
        }
        return Ke.ke_result.KE_OK;
    }

    static void AddParts(Ke.ke_assembly* assembly, Ke.ke_part* all, nuint count)
    {
        for (nuint i = 0; i < count; i++) Check("add_part", assembly->add_part(assembly, &all[i]));
    }

    static void AddTemplate(Ke.ke_assembly* a, delegate*<Ke.ke_composition_handle*, Ke.ke_result> create)
    {
        Ke.ke_composition_handle handle = default;
        Check("template", create(&handle));
        Check("compose", handle.@ref->compose(handle.@ref, a));
        handle.destroy(handle.@ref);
    }

    static void Compose(Ke.ke_assembly* a)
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
        s_slot = new Ke.ke_part_slot { name = "node_types", contract = "ke_node_types", cardinality = Ke.ke_part_cardinality.KE_PART_CARDINALITY_ONE };
        s_part = new Ke.ke_part { name = "pong_nodes", slots = (Ke.ke_part_slot*)Unsafe.AsPointer(ref s_slot), slot_count = 1, create = &PongCreate };
        Check("add_part", a->add_part(a, (Ke.ke_part*)Unsafe.AsPointer(ref s_part)));

        AddTemplate(a, &Ke.ke_composition_template_runtime_create);
        AddTemplate(a, &Ke.ke_composition_template_audio_create);
        AddTemplate(a, &Ke.ke_composition_template_physics2d_create);
        Check("add_instance", a->add_instance(a, "pong_nodes", "pong_nodes", null));
        Check("add_instance", a->add_instance(a, "runner", "runner_headless", "runner"));
    }

    static void* InstanceOf(Ke.ke_assembly* a, byte* name, byte* contract)
    {
        void* instance = null;
        Check(name, a->get(a, name, contract, &instance));
        return instance;
    }

    static void SpawnProbe(Ke.ke_assembly* a)
    {
        var types = (Ke.ke_node_types*)InstanceOf(a, "node_types", "ke_node_types");
        var preUpdate = (Ke.ke_schedule*)InstanceOf(a, "pre_update", "ke_schedule");
        uint scoreChanged = Pong.State()->ScoreChanged;
        uint* events = stackalloc uint[1] { scoreChanged };
        var probe = new Ke.ke_node_type_desc { name = "test.probe", events = events, event_count = 1, update = &ProbeUpdate, on = &ProbeOn };
        uint type = (uint)KernelEngine.Api.ComponentInvalid;
        Check("register the probe", types->register_type(types, &probe, &type));
        CULong node = default;
        Check("spawn the probe", types->spawn(types, preUpdate->commands(preUpdate), type, "Probe", default, null, 0, &node));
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
        Check("file system", Ke.ke_file_system_std_create(projectDir, &files));
        Ke.ke_configuration_handle configuration = default;
        Check("configuration", Ke.ke_configuration_create(&configuration));
        Ke.ke_configuration_source_handle source = default;
        Check("configuration source", Ke.ke_configuration_toml_create(files.@ref, &source));
        Check("loading the project", source.@ref->load(source.@ref, configuration.@ref, projectFile));

        Ke.ke_assembly_handle assembly = default;
        Check("assembly", Ke.ke_assembly_default_create(configuration.@ref, &assembly));
        Ke.ke_assembly* a = assembly.@ref;
        Check("route_log", a->route_log(a, &PrintLog, null));
        Check("add_external", a->add_external(a, "file_system", "ke_file_system", files.@ref));
        Compose(a);
        Check("resolve", a->resolve(a, &PrintFailure, null));
        Ke.ke_result made = Ke.ke_result.KE_RESULT_PENDING;
        while (made == Ke.ke_result.KE_RESULT_PENDING) made = a->advance(a);
        Check("advance", made);

        SpawnProbe(a);
        long frameBudget = configuration.@ref->get_int(configuration.@ref, "runner", "frames", 0);
        var runner = (Ke.ke_runner*)InstanceOf(a, "runner", "ke_runner");
        Ke.ke_result ran = runner->run(runner);

        assembly.destroy(assembly.@ref);
        source.destroy(source.@ref);
        configuration.destroy(configuration.@ref);
        files.destroy(files.@ref);

        Check("run", ran);
        return Verify(frameBudget);
    }
}
