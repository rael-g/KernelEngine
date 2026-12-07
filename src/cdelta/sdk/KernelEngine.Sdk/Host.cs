using Std;

namespace KernelEngine.Sdk;

[Import("kernel_engine/sdk/defaults.h", Only = ["ke_", "KE_"])]
public static unsafe partial class Native { }

[InlineArray(16)]
public unsafe struct Compositions
{
    public nint Element;
}

public unsafe struct KernelEngineHost : IHost, IServiceProvider
{
    public Native.ke_sdk_host Project;
    public Compositions Compose;
    public int ComposeCount;
    public ILogger Logger;
    public bool HasLogger;
    public bool Opened;
    public bool Started;

    public uint Open(byte* project)
    {
        Native.ke_result made = Native.ke_sdk_host_open(project, (Native.ke_sdk_host*)Unsafe.AsPointer(ref Project));
        Opened = true;
        if (made == Native.ke_result.KE_OK) made = Native.ke_sdk_default_parts(Project.assembly.@ref);
        return (uint)made;
    }

    public void UseLogger(ILogger logger)
    {
        Logger = logger;
        HasLogger = true;
    }

    public void Add(delegate*<void*, uint> compose)
    {
        Compose[ComposeCount++] = (nint)compose;
    }

    public uint Start()
    {
        if (Started) return 0;
        Native.ke_assembly* a = Project.assembly.@ref;
        Native.ke_result made = Native.ke_result.KE_OK;
        if (HasLogger) made = a->route_log(a, &RouteLog, Unsafe.AsPointer(ref this));
        for (int i = 0; made == Native.ke_result.KE_OK && i < ComposeCount; i++) made = (Native.ke_result)((delegate*<void*, uint>)(void*)Compose[i])(a);
        if (made == Native.ke_result.KE_OK) made = Native.ke_sdk_project_compose((Native.ke_sdk_host*)Unsafe.AsPointer(ref Project));
        if (made == Native.ke_result.KE_OK) made = a->resolve(a, &Native.ke_sdk_report_failure, null);
        if (made == Native.ke_result.KE_OK) made = Native.ke_result.KE_RESULT_PENDING;
        while (made == Native.ke_result.KE_RESULT_PENDING) made = a->advance(a);
        Started = made == Native.ke_result.KE_OK;
        return (uint)made;
    }

    public uint Run()
    {
        uint made = Start();
        if (made != 0) return made;
        var runner = (Native.ke_runner*)GetKeyedService("runner", "ke_runner");
        if (runner == null) return (uint)Native.ke_result.KE_RESULT_NOT_FOUND;
        return (uint)runner->run(runner);
    }

    public void Stop()
    {
        if (!Opened) return;
        Native.ke_sdk_host_close((Native.ke_sdk_host*)Unsafe.AsPointer(ref Project));
        Opened = false;
        Started = false;
    }

    public void* GetKeyedService(byte* name, byte* contract)
    {
        if (!Started) return null;
        Native.ke_assembly* a = Project.assembly.@ref;
        void* instance = null;
        return a->get(a, name, contract, &instance) == Native.ke_result.KE_OK ? instance : null;
    }

    static void RouteLog(void* context, Native.ke_log_level level, byte* scope, byte* message)
    {
        ref KernelEngineHost host = ref Unsafe.AsRef<KernelEngineHost>(context);
        host.Logger.Log((LogLevel)(uint)level, scope, message);
    }
}
