using System.Numerics;

using KernelEngine.Physics;

namespace Pong;

/// <summary>The shape sets the scenes name in their bodies' <c>shapes</c>, made in code.</summary>
static class Shapes
{
    /// <summary>Creates the ball, paddle and wall shape sets in <paramref name="shapeSets"/>.</summary>
    /// <param name="shapeSets">The shape sets of the world the bodies of the scenes are made in.</param>
    public static void Create(IShapeSets2d shapeSets)
    {
        Box(shapeSets, "pong.ball", new(0.18f, 0.18f), 0.0f);
        Box(shapeSets, "pong.paddle", new(0.15f, 0.9f), 0.3f);
        Box(shapeSets, "pong.wall", new(8.0f, 0.25f), 0.3f);
    }

    static void Box(IShapeSets2d shapeSets, string name, Vector2 halfExtents, float friction) =>
        shapeSets.Create(name, [new ShapeDesc2d { Kind = ShapeKind2d.Box, HalfExtents = halfExtents, Friction = friction, Bounciness = 1.0f, Density = 1.0f }]);
}
