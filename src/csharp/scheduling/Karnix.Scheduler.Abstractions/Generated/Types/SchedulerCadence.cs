using System.Numerics;

namespace Karnix.Scheduler;

public enum SchedulerCadence : uint
{
    EveryTick = 0,
    Fixed = 1,
    Startup = 2,
    Shutdown = 3,
}
