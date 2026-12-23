using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Render;

public partial struct RenderSceneComponentIds
{
    public global::Karnix.Ecs.ComponentId Mesh;
    public global::Karnix.Ecs.ComponentId Camera;
    public global::Karnix.Ecs.ComponentId DirectionalLight;
    public global::Karnix.Ecs.ComponentId PointLight;
    public global::Karnix.Ecs.ComponentId SpotLight;
    public global::Karnix.Ecs.ComponentId AmbientLight;
    public global::Karnix.Ecs.ComponentId Skybox;
    public global::Karnix.Ecs.ComponentId Sprite2D;
    public global::Karnix.Ecs.ComponentId Label;
    public global::Karnix.Ecs.ComponentId WorldTransform;
}
