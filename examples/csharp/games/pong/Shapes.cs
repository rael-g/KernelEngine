using System.Numerics;

using KernelEngine.Physics;

namespace Pong;

/// <summary>The shape sets the scenes name in their bodies' <c>shapes</c>, made in code.</summary>
static class Shapes
{
    /// <summary>Creates the ball, paddle and wall shape sets in <paramref name="physics"/>.</summary>
    /// <param name="physics">The physics service the bodies of the scenes are made in.</param>
    public static void Create(IPhysics2D physics)
    {
        Box(physics, "pong.ball", new(0.18f, 0.18f), 0.0f);
        Box(physics, "pong.paddle", new(0.15f, 0.9f), 0.3f);
        Box(physics, "pong.wall", new(8.0f, 0.25f), 0.3f);
    }

    static void Box(IPhysics2D physics, string name, Vector2 halfExtents, float friction) =>
        physics.CreateShapeSet(name, [new ShapeDesc2d { Kind = ShapeKind2d.Box, HalfExtents = halfExtents, Friction = friction, Bounciness = 1.0f, Density = 1.0f }]);
}
