using System.Numerics;

using KernelEngine.Framework.Nodes;
using KernelEngine.Framework.Nodes.Native;

namespace Pong;

/// <summary>A paddle: moves up and down along its action's axis, kept inside the walls.</summary>
[NodeType("pong.paddle")]
partial class Paddle : KinematicBody
{
    const float FieldHalfHeight = 4.5f;
    const float WallHalfThickness = 0.25f;

    /// <summary>The axis action moving the paddle.</summary>
    [Export] public partial ref ActionRef MoveAction { get; }

    /// <summary>Speed in metres per second.</summary>
    [Export] public partial float Speed { get; set; }

    /// <summary>Half the paddle's height, which keeps it inside the walls.</summary>
    [Export] public partial float HalfHeight { get; set; }

    public Paddle()
    {
        Speed = 7.0f;
        HalfHeight = 0.9f;
    }

    void FixedUpdate()
    {
        var vy = Axis(MoveAction) * Speed;
        var maxY = FieldHalfHeight - WallHalfThickness - HalfHeight;
        if (vy > 0 && Transform2D.Position.Y >= maxY) vy = 0;
        if (vy < 0 && Transform2D.Position.Y <= -maxY) vy = 0;
        Body.LinearVelocity = new Vector2(0.0f, vy);
    }
}
