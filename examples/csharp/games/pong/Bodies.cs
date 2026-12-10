using KernelEngine.Common;
using KernelEngine.Framework.Nodes;
using KernelEngine.Physics;

namespace Pong;

/// <summary>A rigidbody node: <c>rigidbody2d</c> and the <c>transform2d</c> it moves.</summary>
abstract class RigidBody : Node
{
    /// <summary>The <c>transform2d</c> of the node a behaviour is visiting.</summary>
    protected ref Transform2DComponent Transform2D => ref Component<Transform2DComponent>(SpatialConstants.ComponentNameTransform2D);

    /// <summary>The <c>rigidbody2d</c> of the node a behaviour is visiting.</summary>
    protected ref Rigidbody2DComponent Body => ref Component<Rigidbody2DComponent>(PhysicsComponentsConstants.ComponentNameRigidbody2D);

    /// <inheritdoc/>
    protected override IEnumerable<NodeWith> With => [.. base.With, .. PhysicsNodeTypes.Rigidbody2DNodeWith];
}

/// <summary>A kinematic body node: <c>kinematic_body2d</c> and the <c>transform2d</c> it moves.</summary>
abstract class KinematicBody : Node
{
    /// <summary>The <c>transform2d</c> of the node a behaviour is visiting.</summary>
    protected ref Transform2DComponent Transform2D => ref Component<Transform2DComponent>(SpatialConstants.ComponentNameTransform2D);

    /// <summary>The <c>kinematic_body2d</c> of the node a behaviour is visiting.</summary>
    protected ref KinematicBody2DComponent Body => ref Component<KinematicBody2DComponent>(PhysicsComponentsConstants.ComponentNameKinematicBody2D);

    /// <inheritdoc/>
    protected override IEnumerable<NodeWith> With => [.. base.With, .. PhysicsNodeTypes.KinematicBody2DNodeWith];
}
