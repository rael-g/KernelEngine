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

[NativeTypeName("unsigned int")]
public enum NativeActionType : uint
{
    Button = 0,
    Axis1D = 1,
    Axis2D = 2,
    Axis3D = 3,
}
