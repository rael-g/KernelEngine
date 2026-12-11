using CDelta;
using Std;

namespace KernelEngine.Sdk;

[InlineArray(16)]
public unsafe struct Compositions
{
    public nint Element;
}

public unsafe struct KernelEngineHost : IHost, IServiceProvider
{
    public Ke.ke_sdk_host Project;
    public Compositions Compose;
    public int ComposeCount;
    public ILogger Logger;
    public bool HasLogger;
    public bool Opened;
    public bool Started;

    public uint Open(byte* project)
    {
        Ke.ke_result made = Ke.ke_sdk_host_open(project, (Ke.ke_sdk_host*)Unsafe.AsPointer(ref Project));
        Opened = true;
        if (made == Ke.ke_result.KE_OK) made = Ke.ke_sdk_default_parts(Project.assembly.@ref);
        return (uint)made;
    }

    public void UseLogger(ILogger logger)
    {
        Logger = logger;
        HasLogger = true;
    }

    public void Add(delegate*<IAssembly, uint> compose)
    {
        Compose[ComposeCount++] = (nint)compose;
    }

    public uint Start()
    {
        if (Started) return 0;
        IAssembly assembly = Project.assembly.Ref();
        Ke.ke_assembly* a = Project.assembly.@ref;
        Ke.ke_result made = Ke.ke_result.KE_OK;
        if (HasLogger) made = a->route_log(a, &RouteLog, Unsafe.AsPointer(ref this));
        for (int i = 0; made == Ke.ke_result.KE_OK && i < ComposeCount; i++) made = (Ke.ke_result)((delegate*<IAssembly, uint>)Compose[i])(assembly);
        if (made == Ke.ke_result.KE_OK) made = Ke.ke_sdk_project_compose((Ke.ke_sdk_host*)Unsafe.AsPointer(ref Project));
        if (made == Ke.ke_result.KE_OK) made = a->resolve(a, &Ke.ke_sdk_report_failure, null);
        if (made != Ke.ke_result.KE_OK) return (uint)made;
        var advanced = assembly.Advance();
        while (advanced.TryGet(out _, out ResultError error) is false && error == ResultError.Pending) advanced = assembly.Advance();
        Started = advanced.TryGet(out _, out ResultError failure);
        return Started ? 0 : (uint)failure;
    }

    public uint Run()
    {
        uint made = Start();
        if (made != 0) return made;
        void* runner = GetKeyedService("runner", "ke_runner");
        if (runner == null) return (uint)Ke.ke_result.KE_RESULT_NOT_FOUND;
        return RunnerBridge.FromRaw(runner).Run().TryGet(out _, out ResultError error) ? 0 : (uint)error;
    }

    public void Stop()
    {
        if (!Opened) return;
        Ke.ke_sdk_host_close((Ke.ke_sdk_host*)Unsafe.AsPointer(ref Project));
        Opened = false;
        Started = false;
    }

    public void* GetKeyedService(byte* name, byte* contract)
    {
        if (!Started) return null;
        Ke.ke_assembly* a = Project.assembly.@ref;
        void* instance = null;
        return a->get(a, name, contract, &instance) == Ke.ke_result.KE_OK ? instance : null;
    }

    static void RouteLog(void* context, Ke.ke_log_level level, byte* scope, byte* message)
    {
        ref KernelEngineHost host = ref Unsafe.AsRef<KernelEngineHost>(context);
        host.Logger.Log((LogLevel)(uint)level, scope, message);
    }
}
