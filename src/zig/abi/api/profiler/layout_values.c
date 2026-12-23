#include <stddef.h>
#include <karnix/diagnostics/profiler.h>
const unsigned long long layout_values[] = {
    sizeof(ke_profiler),
    offsetof(ke_profiler, handle),
    offsetof(ke_profiler, zone_begin),
    offsetof(ke_profiler, zone_end),
    offsetof(ke_profiler, frame_mark),
    offsetof(ke_profiler, plot),
    offsetof(ke_profiler, duration),
    sizeof(ke_profiler_handle),
    offsetof(ke_profiler_handle, ref),
    offsetof(ke_profiler_handle, destroy),
    0,
};
