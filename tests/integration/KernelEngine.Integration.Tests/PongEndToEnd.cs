using KernelEngine.Assembly.Templates;
using KernelEngine.Ecs;
using KernelEngine.Framework;
using KernelEngine.Framework.Nodes;
using KernelEngine.Physics;
using KernelEngine.Schedule.Native;

using Microsoft.Extensions.DependencyInjection;

using Pong;

using Xunit;

namespace KernelEngine.Integration.Tests;

/// <summary>One frame of the game as the probe saw it.</summary>
readonly record struct FrameSample(bool Menu, bool Match, int Sounds, int Left, int Right);

/// <summary>The fields of a match node, laid out as the node type declares them.</summary>
unsafe struct MatchFields
{
    public fixed byte ScoreSound[256];
    public float ScoreVolume;
    public int Left;
    public int Right;
    public bool Serving;
}

/// <summary>Records, every frame, which scene is shown, whether a goal sound node exists and the last score raised.</summary>
[NodeType("test.pong_probe")]
partial class PongProbe : Node
{
    internal static readonly List<FrameSample> Samples = [];
    internal static int Left;
    internal static int Right;
    internal static int Scores;
    internal static ComponentId MatchComponent;

    void Update()
    {
        var root = Ctx.Parent(Self);
        var match = Find(root, "Match");
        if (match.Value != 0)
        {
            ref var scored = ref Ctx.Component<MatchFields>(match, MatchComponent);
            Left = scored.Left;
            Right = scored.Right;
        }
        var sounds = match.Value != 0 && Ctx.Child(match, "Sound").Value != 0 ? 1 : 0;
        Samples.Add(new FrameSample(Find(root, "Controller").Value != 0, match.Value != 0, sounds, Left, Right));
    }

    [On<ScoreChanged>]
    void OnScore(ScoreChanged score)
    {
        Scores++;
    }

    Entity Find(Entity parent, string name)
    {
        var found = Ctx.Child(parent, name);
        for (var c = Ctx.FirstChild(parent); found.Value == 0 && c.Value != 0; c = Ctx.NextSibling(c)) found = Find(c, name);
        return found;
    }
}

public class PongEndToEnd
{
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

    static bool Holds(IReadOnlyList<FrameSample> samples, int first, int last, Func<FrameSample, bool> predicate) =>
        last < samples.Count && Enumerable.Range(first, last - first + 1).All(f => predicate(samples[f]));

    [Fact]
    public unsafe void The_whole_loop_runs_from_the_menu_to_the_exit_before_the_frame_budget()
    {
        PongProbe.Samples.Clear();
        PongProbe.Left = PongProbe.Right = PongProbe.Scores = 0;
        using var services = new ServiceCollection().AddDefaultKernelEngine(Path.Combine(AppContext.BaseDirectory, "pong"), assembly =>
        {
            using (var runtime = new TemplateRuntimeComposition()) runtime.Compose(assembly);
            using (var audio = new TemplateAudioComposition()) audio.Compose(assembly);
            using (var physics = new TemplatePhysics2DComposition()) physics.Compose(assembly);
            assembly.AddInstance("runner", "runner_headless", "runner");
        }).BuildServiceProvider();
        var host = services.GetRequiredService<KernelEngineHost>();
        host.Start();
        Shapes.Create(services.GetRequiredKeyedService<IShapeSets2d>("physics"));
        var nodes = services.GetRequiredService<NodeWorld>();
        nodes.RegisterEvent<GoalScored>();
        nodes.RegisterEvent<ServeRequested>();
        nodes.RegisterEvent<ScoreChanged>();
        nodes.Register(new Match());
        nodes.Register(new Paddle());
        nodes.Register(new Ball());
        nodes.Register(new Scoreboard());
        nodes.Register(new MenuController());
        nodes.Register(new PongProbe());
        PongProbe.MatchComponent = services.GetRequiredKeyedService<INodeTypes>("node_types").FindComponent("pong.match");
        var preUpdate = Schedule.Schedule.Borrow((ke_schedule*)host.Instance("pre_update", "ke_schedule"));
        services.GetRequiredKeyedService<INodeTypes>("node_types").Spawn(preUpdate.Commands(), nodes.Type("test.pong_probe"), "Probe", default, []);
        var budget = services.GetRequiredService<DefaultProject>().Configuration.GetInt("runner", "frames", 0);

        host.Run();

        var samples = PongProbe.Samples;

        Assert.True(Holds(samples, MenuShownFirst, MenuShownLast, s => s.Menu && !s.Match), $"the menu is shown before Launch, frames {MenuShownFirst}..{MenuShownLast}");
        Assert.True(Holds(samples, MatchShownFirst, MatchShownLast, s => s.Match && !s.Menu), $"Launch leaves the menu for the match, frames {MatchShownFirst}..{MatchShownLast}");
        Assert.True(Holds(samples, MatchShownFirst, ServeFrame - 1, s => s.Left == 0 && s.Right == 0), $"the match starts at 0-0, frames {MatchShownFirst}..{ServeFrame - 1}");

        var goal = samples.Select((s, f) => (s, f)).Where(t => t.f >= ServeFrame && t.s.Left + t.s.Right > 0).Select(t => t.f).DefaultIfEmpty(samples.Count).First();
        Assert.True(goal >= GoalFirst && goal <= GoalLast, $"a goal changes the score after the serve, frames {GoalFirst}..{GoalLast}, was {goal}");
        Assert.True(samples.Skip(goal).Take(SoundSpawnSlack + 1).Any(s => s.Sounds > 0), $"the goal's sound node spawns, frames {goal}..{goal + SoundSpawnSlack}");
        Assert.True(Holds(samples, goal + SoundGoneFirst, goal + SoundGoneLast, s => s.Sounds == 0), $"the goal's sound node is gone once its sound ends, frames {goal + SoundGoneFirst}..{goal + SoundGoneLast}");
        Assert.True(PongProbe.Scores == 1 && PongProbe.Left + PongProbe.Right == 1, $"exactly one goal is scored before Quit, frames {GoalFirst}..{MenuReturnFirst}");

        Assert.True(Holds(samples, MenuReturnFirst, MenuReturnLast, s => s.Menu && !s.Match), $"Quit returns from the match to the menu, frames {MenuReturnFirst}..{MenuReturnLast}");
        Assert.True(samples.Count >= ExitFirst && samples.Count <= ExitLast && samples.Count < budget, $"a second Quit exits before the frame budget of {budget}, frames {ExitFirst}..{ExitLast}, ran {samples.Count}");
    }
}
