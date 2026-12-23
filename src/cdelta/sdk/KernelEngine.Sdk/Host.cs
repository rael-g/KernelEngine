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

    public uint Open(CString project)
    {
        Opened = KernelEngine.Api.SdkHostOpen(project).TryGet(out Project, out ResultError failure);
        if (!Opened) return (uint)failure;
        return KernelEngine.Api.SdkDefaultParts(AssemblyBridge.FromRaw(Project.assembly)).TryGet(out _, out ResultError rejected) ? 0 : (uint)rejected;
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
        IAssembly assembly = AssemblyBridge.FromRaw(Project.assembly);
        Ke.ke_assembly* a = Project.assembly;
        uint made = 0;
        if (HasLogger) made = (uint)a->route_log(a, &RouteLog, Unsafe.AsPointer(ref this));
        for (int i = 0; made == 0 && i < ComposeCount; i++) made = ((delegate*<IAssembly, uint>)Compose[i])(assembly);
        if (made == 0 && KernelEngine.Api.SdkProjectCompose(in Project).TryGet(out _, out ResultError composed) is false) made = (uint)composed;
        if (made != 0) return made;
        Started = KernelEngine.Api.SdkHostStart(in Project).TryGet(out _, out ResultError failure);
        return Started ? 0 : (uint)failure;
    }

    public uint Run()
    {
        uint made = Start();
        if (made != 0) return made;
        return KernelEngine.Api.SdkHostRun(in Project).TryGet(out _, out ResultError error) ? 0 : (uint)error;
    }

    public void Stop()
    {
        if (!Opened) return;
        KernelEngine.Api.SdkHostClose(ref Project);
        Opened = false;
        Started = false;
    }

    public void* GetKeyedService(byte* name, byte* contract)
    {
        if (!Started) return null;
        Ke.ke_assembly* a = Project.assembly;
        void* instance = null;
        return a->get(a, name, contract, &instance) == Ke.ke_result.KE_OK ? instance : null;
    }

    static void RouteLog(void* context, Ke.ke_log_level level, byte* scope, byte* message)
    {
        ref KernelEngineHost host = ref Unsafe.AsRef<KernelEngineHost>(context);
        host.Logger.Log((LogLevel)(uint)level, scope, message);
    }
}
