using Std;

namespace KernelEngine.Sdk;

public struct Options<T> : IOptions<T> where T : unmanaged
{
    public T Value;

    public Options(T value)
    {
        Value = value;
    }

    public readonly T GetValue() => Value;
}
