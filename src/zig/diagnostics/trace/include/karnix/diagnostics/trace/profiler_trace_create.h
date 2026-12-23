#ifndef KARNIX_DIAGNOSTICS_TRACE_PROFILER_TRACE_CREATE_H_
#define KARNIX_DIAGNOSTICS_TRACE_PROFILER_TRACE_CREATE_H_

#include <karnix/configuration/settings.h>
#include <karnix/common/export.h>
#include <karnix/diagnostics/profiler.h>
#include <karnix/io/io.h>

#ifdef __cplusplus
extern "C" {
#endif


#ifndef KE_DIAGNOSTICS_TRACE_CREATE_API
#  ifdef KE_DIAGNOSTICS_TRACE_CREATE_EXPORT
#    define KE_DIAGNOSTICS_TRACE_CREATE_API KE_EXPORT
#  else
#    define KE_DIAGNOSTICS_TRACE_CREATE_API KE_IMPORT
#  endif
#endif

/**
 * Creates a profiler that keeps what it is given in memory, in a buffer for each thread that calls it, and writes it
 * when destroyed as a trace in the Chrome JSON format, which Perfetto opens. A buffer that is full keeps what it
 * holds and refuses the rest, so a trace has the first events of a run. It starts no thread.
 * @param io [borrowed] Writes the trace; outlives the profiler.
 * @param settings [borrowed] Read once: `path`, a string, the file to write, default `trace.json`;
 *        `event_capacity`, an integer, how many events a thread keeps, default 65536, a zone being two;
 *        `thread_capacity`, an integer, how many threads may call it, default 64.
 * @param out_profiler [out] Receives the profiler, whose destroy waits for the file to be written; left zeroed on
 *        failure.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null argument or a setting refused; KE_RESULT_OUT_OF_MEMORY.
 */
KE_DIAGNOSTICS_TRACE_CREATE_API ke_result ke_profiler_trace_create(ke_io *io, ke_settings *settings, ke_profiler_handle *out_profiler);

#ifdef __cplusplus
}
#endif

#endif
