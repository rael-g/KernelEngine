using System.Numerics;

using KernelEngine.Completion.Native;
using KernelEngine.Result.Native;

namespace KernelEngine.Async.Native;

public unsafe partial struct ke_async_ctx
{
    public void* handle;

    [NativeTypeName("bool (*)(ke_async_ctx *)")]
    public delegate* unmanaged[Cdecl]<ke_async_ctx*, bool> cancelled;
}
