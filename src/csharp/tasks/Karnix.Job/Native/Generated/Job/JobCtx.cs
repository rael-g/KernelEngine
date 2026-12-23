using System.Numerics;

using Karnix.Completion.Native;
using Karnix.Result.Native;

namespace Karnix.Job.Native;

public unsafe partial struct JobCtx
{
    [NativeTypeName("const ke_result *")]
    public Karnix.Result.Native.Result* DepResults;

    [NativeTypeName("uint32_t")]
    public uint DepCount;
}
