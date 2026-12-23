using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Input;
using global::Karnix.Logger;

using Karnix.Asset.Native;
using Karnix.Ecs.Native;
using Karnix.Input.Native;
using Karnix.Io.Native;
using Karnix.Part.Native;
using Karnix.Render.Native;
using Karnix.Result.Native;
using Karnix.Schedule.Native;
using Karnix.Settings.Native;
using Karnix.Text.Native;

namespace Karnix.Framework.Native;

public partial struct HierarchyComponent
{
    [NativeTypeName("ke_entity")]
    public global::Karnix.Ecs.Entity Parent;

    [NativeTypeName("ke_entity")]
    public global::Karnix.Ecs.Entity FirstChild;

    [NativeTypeName("ke_entity")]
    public global::Karnix.Ecs.Entity LastChild;

    [NativeTypeName("ke_entity")]
    public global::Karnix.Ecs.Entity NextSibling;

    [NativeTypeName("ke_entity")]
    public global::Karnix.Ecs.Entity PrevSibling;
}
