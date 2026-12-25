using System.Numerics;

using Karnix.Completion.Native;
using Karnix.Result.Native;

namespace Karnix.Async.Native;

public unsafe partial struct ke_async
{
    public void* handle;

    [NativeTypeName("ke_result (*)(ke_async *, const char *, ke_async_fn, void *, ke_completion *const *, uint32_t, ke_completion **)")]
    public delegate* unmanaged[Cdecl]<ke_async*, sbyte*, delegate* unmanaged[Cdecl]<void*, Karnix.Result.Native.Result, ke_async_ctx*, Karnix.Result.Native.Result*, uint, Karnix.Result.Native.Result>, void*, Karnix.Completion.Native.ke_completion**, uint, Karnix.Completion.Native.ke_completion**, Karnix.Result.Native.Result> submit;

    [NativeTypeName("ke_result (*)(ke_async *, ke_completion *)")]
    public delegate* unmanaged[Cdecl]<ke_async*, Karnix.Completion.Native.ke_completion*, Karnix.Result.Native.Result> cancel;

    [NativeTypeName("void (*)(ke_async *)")]
    public delegate* unmanaged[Cdecl]<ke_async*, void> drain;
}
