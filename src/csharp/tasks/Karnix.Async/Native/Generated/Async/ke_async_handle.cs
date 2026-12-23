using System.Numerics;

using Karnix.Completion.Native;
using Karnix.Result.Native;

namespace Karnix.Async.Native;

public unsafe partial struct ke_async_handle
{
    public ke_async* @ref;

    [NativeTypeName("void (*)(ke_async *)")]
    public delegate* unmanaged[Cdecl]<ke_async*, void> destroy;
}
