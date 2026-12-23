#ifndef KARNIX_DIAGNOSTICS_NONE_PROFILER_NONE_CREATE_H_
#define KARNIX_DIAGNOSTICS_NONE_PROFILER_NONE_CREATE_H_

#include <karnix/configuration/settings.h>
#include <karnix/common/export.h>
#include <karnix/diagnostics/profiler.h>

#ifdef __cplusplus
extern "C" {
#endif


#ifndef KE_DIAGNOSTICS_NONE_CREATE_API
#  ifdef KE_DIAGNOSTICS_NONE_CREATE_EXPORT
#    define KE_DIAGNOSTICS_NONE_CREATE_API KE_EXPORT
#  else
#    define KE_DIAGNOSTICS_NONE_CREATE_API KE_IMPORT
#  endif
#endif

/**
 * Creates a profiler that accepts every call and records nothing, for a build that ships without diagnostics.
 * @param settings [borrowed] Read once; it has no keys.
 * @param out_profiler [out] Receives the profiler; left zeroed on failure.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p settings or @p out_profiler, or a key it refuses;
 *         KE_RESULT_OUT_OF_MEMORY.
 */
KE_DIAGNOSTICS_NONE_CREATE_API ke_result ke_profiler_none_create(ke_settings *settings, ke_profiler_handle *out_profiler);

#ifdef __cplusplus
}
#endif

#endif
