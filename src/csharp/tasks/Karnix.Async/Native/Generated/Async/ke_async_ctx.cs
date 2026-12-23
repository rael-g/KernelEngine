using System.Numerics;

using Karnix.Completion.Native;
using Karnix.Result.Native;

namespace Karnix.Async.Native;

public unsafe partial struct ke_async_ctx
{
    public void* handle;

    [NativeTypeName("bool (*)(ke_async_ctx *)")]
    public delegate* unmanaged[Cdecl]<ke_async_ctx*, bool> cancelled;
}
