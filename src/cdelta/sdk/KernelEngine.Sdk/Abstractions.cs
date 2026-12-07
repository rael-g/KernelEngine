using Std;

namespace KernelEngine.Sdk;

public enum LogLevel : uint
{
    Trace = 0,
    Debug = 1,
    Information = 2,
    Warning = 3,
    Error = 4,
    Critical = 5,
}

/// <summary>Receives the lines a category of the engine logs.</summary>
public unsafe interface ILogger
{
    /// <summary>Writes @p message, a NUL-terminated UTF-8 text valid during the call, under @p category.</summary>
    void Log(LogLevel level, byte* category, byte* message);
}

/// <summary>Finds the instances of an engine by the name the composition gave them.</summary>
public unsafe interface IServiceProvider
{
    /// <summary>The instance named @p name as the vtable of @p contract, or null when there is none or the host has not started.</summary>
    void* GetKeyedService(byte* name, byte* contract);
}

/// <summary>The life of an engine: it starts, runs on the calling thread until it ends, and stops.</summary>
public interface IHost
{
    /// <summary>Resolves the composition and creates every instance; the code of the step that failed, 0 for none.</summary>
    uint Start();

    /// <summary>Starts the host when it has not, then runs the instance `runner` until it ends.</summary>
    uint Run();

    /// <summary>Destroys every instance, the last made first.</summary>
    void Stop();
}

/// <summary>The value of a section of the project file, read once.</summary>
public interface IOptions<T> where T : unmanaged
{
    T GetValue();
}
