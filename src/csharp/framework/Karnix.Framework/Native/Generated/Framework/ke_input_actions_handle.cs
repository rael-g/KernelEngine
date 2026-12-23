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

public unsafe partial struct ke_input_actions_handle
{
    public ke_input_actions* @ref;

    [NativeTypeName("void (*)(ke_input_actions *)")]
    public delegate* unmanaged[Cdecl]<ke_input_actions*, void> destroy;
}
