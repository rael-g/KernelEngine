#ifndef KARNIX_DIAGNOSTICS_PROFILER_H_
#define KARNIX_DIAGNOSTICS_PROFILER_H_

#include <karnix/result/result.h>

#ifdef __cplusplus
extern "C" {
#endif

/// [interface] Records where the time of a frame goes, in coarse zones named by the code that opens them: one for a
/// system, one for a job, never one for an entity. Every slot is callable from any job and from the thread that
/// created the job system, attributes what it records to the calling thread, and takes no lock. The `none`
/// implementation accepts every call and records nothing, and costs the call.
typedef struct ke_profiler {
    void *handle;

    /// Opens a zone on the calling thread, inside the zone that thread has open, if any.
    /// @param name [borrowed,utf8] Names the zone; copied by the call.
    /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p name; KE_RESULT_NOT_SUPPORTED from a thread the
    ///         implementation has no buffer for; KE_RESULT_OUT_OF_MEMORY when the buffer of the calling thread is
    ///         full, the zone dropped.
    ke_result (*zone_begin)(struct ke_profiler *self, const char *name);

    /// Closes the zone the calling thread opened last.
    /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT when the calling thread has no zone open; the codes of `zone_begin`
    ///         otherwise.
    ke_result (*zone_end)(struct ke_profiler *self);

    /// Marks the end of a frame, which the zones since the previous mark belong to.
    /// @return As `zone_begin`, without the invalid argument.
    ke_result (*frame_mark)(struct ke_profiler *self);

    /// Records the value of a quantity at this moment, for a graph over time.
    /// @param name [borrowed,utf8] Names the quantity; copied by the call.
    /// @param value Its value now.
    /// @return As `zone_begin`.
    ke_result (*plot)(struct ke_profiler *self, const char *name, double value);

    /// Records a span that was measured elsewhere, a GPU pass for instance, which ends now and lasted
    /// @p seconds. It is a zone with no children.
    /// @param name [borrowed,utf8] Names the span; copied by the call.
    /// @param seconds How long it lasted; not negative.
    /// @return As `zone_begin`, and KE_RESULT_INVALID_ARGUMENT for a negative @p seconds.
    ke_result (*duration)(struct ke_profiler *self, const char *name, double seconds);
} ke_profiler;

/// [owner]
typedef struct ke_profiler_handle {
    ke_profiler *ref;
    void (*destroy)(ke_profiler *self);
} ke_profiler_handle;

#ifdef __cplusplus
}
#endif

#endif
