using System.Numerics;
using System.Runtime.CompilerServices;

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

public partial struct NameComponent
{
    [NativeTypeName("char[64]")]
    public _NameBytes_e__FixedBuffer NameBytes;

    [InlineArray(64)]
    public partial struct _NameBytes_e__FixedBuffer
    {
        public sbyte e0;
    }
}
