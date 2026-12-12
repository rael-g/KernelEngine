using CDelta;
using KernelEngine;
using KernelEngine.Sdk;
using Std;

internal struct FrameSample
{
    public bool Menu;
    public bool Match;
    public int Bricks;
    public int Score;
    public int Lives;
    public int Level;
    public int State;
}

[InlineArray(4096)]
internal struct FrameSamples
{
    public FrameSample Element;
}

internal static unsafe class Program
{
    const int PathCapacity = 4096;
    const int FrameCapacity = 4096;
    const int MenuShownFirst = 25;
    const int MenuShownLast = 29;
    const int MatchShownFirst = 40;
    const int MatchShownLast = 60;
    const int StartFirst = 50;
    const int ServeFrame = 90;
    const int BrickFirst = 92;
    const int BrickLast = 200;
    const int FirstLossFirst = 100;
    const int FirstLossLast = 280;
    const int SecondLossFirst = 300;
    const int SecondLossLast = 500;
    const int ThirdLossFirst = 520;
    const int ThirdLossLast = 720;
    const int OverFirst = 740;
    const int OverLast = 890;
    const int MenuReturnFirst = 910;
    const int MenuReturnLast = 970;
    const int ExitFirst = 981;
    const int ExitLast = 985;
    const int PointsPerBrick = 10;
    const int LivesAtStart = 3;

    public static FrameSamples s_samples;
    public static uint s_framesSeen;
    public static ScoreChanged s_latest;
    public static int s_bricksAtStart;
    public static uint s_brickComponent;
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

    static void BreakoutRelease(void* instance)
    {
    }

    static Ke.ke_result BreakoutCreate(void* userData, Ke.ke_part_bound* slots, Ke.ke_settings* settings, Ke.ke_owner* output)
    {
        Ke.ke_result made = Breakout.Register(NodeTypesBridge.FromRaw(slots[0].instances[0]), Physics2dBridge.FromRaw(slots[1].instances[0]));
        if (made == Ke.ke_result.KE_OK) *output = new Ke.ke_owner { @ref = Breakout.State(), destroy = &BreakoutRelease };
        return made;
    }

    static ulong FindNode(INodeCtx ctx, ulong parent, CString name)
    {
        ulong found = ctx.Child(parent, name);
        for (ulong c = ctx.FirstChild(parent); found == 0 && c != 0; c = ctx.NextSibling(c))
            found = FindNode(ctx, c, name);
        return found;
    }

    static int CountNodes(INodeCtx ctx, ulong parent, uint component, nuint size)
    {
        int count = 0;
        Ke.ke_node_ctx* raw = NodeCtxBridge.RawTable(ctx);
        for (ulong c = ctx.FirstChild(parent); c != 0; c = ctx.NextSibling(c))
            count += (raw->part(raw, c, component, size) != null ? 1 : 0) + CountNodes(ctx, c, component, size);
        return count;
    }

    static Ke.ke_result ProbeOn(Ke.ke_node_ctx* raw, void* userData)
    {
        INodeCtx ctx = NodeCtxBridge.FromRaw(raw);
        Ke.ke_node_cursor cursor = default;
        while (ctx.Next(out cursor)) s_latest = *(ScoreChanged*)cursor.@event;
        return Ke.ke_result.KE_OK;
    }

    static Ke.ke_result ProbeUpdate(Ke.ke_node_ctx* raw, void* userData, float dt)
    {
        INodeCtx ctx = NodeCtxBridge.FromRaw(raw);
        Ke.ke_node_cursor cursor = default;
        while (ctx.Next(out cursor))
        {
            if (s_framesSeen >= FrameCapacity) return Ke.ke_result.KE_OK;
            FrameSample* sample = (FrameSample*)Unsafe.AsPointer(ref s_samples[(int)s_framesSeen++]);
            ulong root = ctx.Parent(cursor.self);
            sample->Menu = FindNode(ctx, root, "Controller") != 0;
            ulong match = FindNode(ctx, root, "Match");
            sample->Match = match != 0;
            uint brick = s_brickComponent;
            sample->Bricks = match != 0 && brick != 0 ? CountNodes(ctx, match, brick, (nuint)sizeof(Brick)) : 0;
            sample->Score = s_latest.Score;
            sample->Lives = s_latest.Lives;
            sample->Level = s_latest.Level;
            sample->State = s_latest.State;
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
        for (nuint i = 0; i < count; i++) Check("add_part", assembly.AddPart(in all[i]));
    }

    static void AddTemplate(IAssembly a, Result<Ke.ke_composition_handle, ResultError> created)
    {
        Ke.ke_composition_handle handle = default;
        Check("template", created, &handle);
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
        s_part = new Ke.ke_part { name = "breakout_nodes", slots = (Ke.ke_part_slot*)Unsafe.AsPointer(ref s_slots), slot_count = 2, create = &BreakoutCreate };
        Check("add_part", a.AddPart(in s_part));

        AddTemplate(a, KernelEngine.Api.CompositionTemplateRuntimeCreate());
        AddTemplate(a, KernelEngine.Api.CompositionTemplateAudioCreate());
        AddTemplate(a, KernelEngine.Api.CompositionTemplatePhysics2dCreate());
        Check("add_instance", a.AddInstance("breakout_nodes", "breakout_nodes", null));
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
        ISchedule preUpdate = ScheduleBridge.FromRaw(InstanceOf(a, "pre_update", "ke_schedule"));
        Ke.ke_node_handler* handlers = stackalloc Ke.ke_node_handler[2];
        handlers[0] = new Ke.ke_node_handler { @event = "breakout.score_changed", on = &ProbeOn, size = (nuint)sizeof(ScoreChanged) };
        handlers[1] = default;
        var probe = new Ke.ke_node_type_desc { name = "test.probe", handlers = handlers, update = &ProbeUpdate };
        uint brickComponent = 0;
        Check("brick component", nodes.FindComponent("breakout.brick"), &brickComponent);
        s_brickComponent = brickComponent;
        uint type = 0;
        Check("register the probe", nodes.RegisterType(in probe), &type);
        ulong node = 0;
        Check("spawn the probe", nodes.Spawn(preUpdate.Commands(), type, "Probe", default, default), &node);
    }

    static void Expect(bool ok, byte* what, uint first, uint last)
    {
        if (ok) return;
        C.fprintf(C.stderr, "FAILED: %s (expected within frames %u..%u)\n", __arglist(what, first, last));
        s_failures++;
    }

    static bool InMenu(FrameSample* s) => s->Menu && !s->Match;
    static bool InMatch(FrameSample* s) => s->Match && !s->Menu;
    static bool FreshMatch(FrameSample* s) => s->Score == 0 && s->Lives == LivesAtStart && s->Level == 1 && s->State == Breakout.StateServing && s->Bricks == s_bricksAtStart;
    static bool ScoresWhatItBroke(FrameSample* s) => s->Score == PointsPerBrick * (s_bricksAtStart - s->Bricks);
    static bool GameIsOver(FrameSample* s) => s->Lives == 0 && s->State == Breakout.StateGameOver;
    static bool BrokeABrick(FrameSample* s) => s->Bricks < s_bricksAtStart;
    static bool LostALife(FrameSample* s) => s->Lives == LivesAtStart - 1;
    static bool LostTwoLives(FrameSample* s) => s->Lives == LivesAtStart - 2;
    static bool LostEveryLife(FrameSample* s) => s->Lives == 0;

    static bool Always(uint first, uint last, delegate*<FrameSample*, bool> holds)
    {
        if (last >= s_framesSeen) return false;
        for (uint f = first; f <= last; ++f)
            if (!holds((FrameSample*)Unsafe.AsPointer(ref s_samples[(int)f]))) return false;
        return true;
    }

    static uint FirstFrameWhere(uint from, delegate*<FrameSample*, bool> holds)
    {
        for (uint f = from; f < s_framesSeen; ++f)
            if (holds((FrameSample*)Unsafe.AsPointer(ref s_samples[(int)f]))) return f;
        return s_framesSeen;
    }

    static int Verify(long frameBudget)
    {
        s_bricksAtStart = s_framesSeen > StartFirst ? s_samples[StartFirst].Bricks : 0;
        Expect(Always(MenuShownFirst, MenuShownLast, &InMenu), "the menu is shown before Launch", MenuShownFirst, MenuShownLast);
        Expect(Always(MatchShownFirst, MatchShownLast, &InMatch), "Launch leaves the menu for the match", MatchShownFirst, MatchShownLast);
        Expect(s_bricksAtStart > 0 && Always(StartFirst, ServeFrame - 1, &FreshMatch), "the match starts on level 1 with every brick, no score and every life", StartFirst, ServeFrame - 1);

        uint broke = FirstFrameWhere(ServeFrame, &BrokeABrick);
        Expect(broke >= BrickFirst && broke <= BrickLast, "the ball breaks a brick after the serve", BrickFirst, BrickLast);
        Expect(s_framesSeen > OverLast && s_samples[OverLast].Score >= PointsPerBrick, "a brick the ball broke scores its points", BrickFirst, OverLast);

        uint firstLoss = FirstFrameWhere(ServeFrame, &LostALife);
        Expect(firstLoss >= FirstLossFirst && firstLoss <= FirstLossLast, "a ball past the paddle costs a life", FirstLossFirst, FirstLossLast);
        uint secondLoss = FirstFrameWhere(ServeFrame, &LostTwoLives);
        Expect(secondLoss >= SecondLossFirst && secondLoss <= SecondLossLast, "the second serve is lost too", SecondLossFirst, SecondLossLast);
        uint thirdLoss = FirstFrameWhere(ServeFrame, &LostEveryLife);
        Expect(thirdLoss >= ThirdLossFirst && thirdLoss <= ThirdLossLast, "the third serve is lost, and with it the last life", ThirdLossFirst, ThirdLossLast);
        Expect(Always(OverFirst, OverLast, &GameIsOver), "without a life the game is over and stays over", OverFirst, OverLast);
        Expect(s_framesSeen > OverLast && s_samples[OverLast].Bricks == s_samples[OverFirst].Bricks, "a Launch once the game is over serves nothing", OverFirst, OverLast);
        Expect(s_framesSeen > OverLast && ScoresWhatItBroke((FrameSample*)Unsafe.AsPointer(ref s_samples[OverLast])), "the score is the points of the bricks broken", OverFirst, OverLast);
        Expect(s_framesSeen > OverLast && s_samples[OverLast].Level == 1, "the level stays 1 while level 1 has bricks", OverFirst, OverLast);

        Expect(Always(MenuReturnFirst, MenuReturnLast, &InMenu), "Quit returns from the match to the menu", MenuReturnFirst, MenuReturnLast);
        Expect(s_framesSeen >= ExitFirst && s_framesSeen <= ExitLast && (long)s_framesSeen < frameBudget, "a second Quit exits before the frame budget", ExitFirst, ExitLast);

        if (s_failures != 0)
        {
            C.fprintf(C.stderr, "frames seen %u\n", __arglist(s_framesSeen));
            return 1;
        }
        C.printf("breakout headless: %u frames of a budget of %lld, score %d, lives %d, level %d\n", __arglist(s_framesSeen, frameBudget, s_latest.Score, s_latest.Lives, s_latest.Level));
        return 0;
    }

    static int Main()
    {
        byte* projectDir = stackalloc byte[PathCapacity];
        byte* projectFile = stackalloc byte[PathCapacity + 16];
        if (Ke.ke_sdk_beside_executable(projectDir, PathCapacity, "cdelta_breakout_headless_project") == 0) Die("finding the project", Ke.ke_result.KE_RESULT_NOT_FOUND);
        C.snprintf(projectFile, PathCapacity + 16, "%s/Project", __arglist(projectDir));

        Ke.ke_file_system_handle files = default;
        Check("file system", Api.FileSystemStdCreate(new CString { Pointer = projectDir }), &files);
        Ke.ke_configuration_handle configuration = default;
        Check("configuration", Api.ConfigurationCreate(), &configuration);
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
