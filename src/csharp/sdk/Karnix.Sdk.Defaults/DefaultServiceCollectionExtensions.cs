using Karnix.Physics;
using Karnix.Physics.Native;

using Microsoft.Extensions.DependencyInjection;

namespace Karnix;

/// <summary>Registration of an engine of every default part.</summary>
public static class DefaultServiceCollectionExtensions
{
    /// <summary>
    /// Registers the project in <paramref name="projectDir"/>, its configuration, and a <see cref="KarnixHost"/>
    /// that opens the assembly of the project with the default parts, writes <paramref name="compose"/> into it, in
    /// order, and last adds the project file's <c>[composition]</c>, which wins over what the game composed.
    /// The instance <c>physics</c> is registered keyed by that name as an <see cref="IPhysics2D"/> and an <see cref="IShapeSets2d"/>.
    /// </summary>
    /// <param name="services">The container.</param>
    /// <param name="projectDir">The directory holding the project file, its scenes and its assets.</param>
    /// <param name="compose">Each adds the game's templates, parts and instances after the default parts.</param>
    public static IServiceCollection AddDefaultKarnix(this IServiceCollection services, string projectDir, params Action<Karnix.Assembly.Assembly>[] compose)
    {
        DefaultProject? project = null;
        services.AddSingleton(_ => project = new DefaultProject(projectDir));
        services.AddSingleton(sp => sp.GetRequiredService<DefaultProject>().Configuration);
        services.AddKarnix(sp => sp.GetRequiredService<DefaultProject>().Open(), [.. compose, assembly => project!.ComposeFile(assembly)]);
        services.AddKarnixInstance("physics", "ke_shape_sets_2d", native => (IShapeSets2d)ShapeSetsOf(native));
        return services.AddKarnixInstance("physics", "ke_physics_2d", native => (IPhysics2D)PhysicsOf(native));
    }

    static unsafe ShapeSets2d ShapeSetsOf(nint native) => ShapeSets2d.Borrow((ke_shape_sets_2d*)native);

    static unsafe Physics2D PhysicsOf(nint native) => Physics2D.Borrow((ke_physics_2d*)native);
}
