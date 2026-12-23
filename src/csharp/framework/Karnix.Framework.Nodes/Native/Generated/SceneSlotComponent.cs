using System.Numerics;
using System.Runtime.CompilerServices;

using global::Karnix.Common;
using global::Karnix.Ecs;
using global::Karnix.Framework.Nodes;

using Karnix.Asset.Native;
using Karnix.Ecs.Native;
using Karnix.Framework.Native;
using Karnix.Io.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;
using Karnix.Schedule.Native;
using Karnix.Scheduler.Native;
using Karnix.Settings.Native;

namespace Karnix.Framework.Nodes.Native;

public partial struct SceneSlotComponent
{
    [NativeTypeName("char[256]")]
    public _PathBytes_e__FixedBuffer PathBytes;

    [NativeTypeName("char[256]")]
    public _LoadedBytes_e__FixedBuffer LoadedBytes;

    [InlineArray(256)]
    public partial struct _PathBytes_e__FixedBuffer
    {
        public sbyte e0;
    }

    [InlineArray(256)]
    public partial struct _LoadedBytes_e__FixedBuffer
    {
        public sbyte e0;
    }
}
