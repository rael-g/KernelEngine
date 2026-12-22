using KernelEngine;
using KernelEngine.Assembly.Templates;
using KernelEngine.Framework.Nodes;
using KernelEngine.Physics;

using Microsoft.Extensions.DependencyInjection;

using Pong;

using var services = new ServiceCollection().AddDefaultKernelEngine(AppContext.BaseDirectory, assembly =>
{
    using (var desktop = new TemplateDesktopComposition()) desktop.Compose(assembly);
    using (var physics = new TemplatePhysics2DComposition()) physics.Compose(assembly);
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

host.Run();
