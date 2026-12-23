#ifndef KARNIX_DIAGNOSTICS_NONE_DIAGNOSTICS_NONE_LOG_H_
#define KARNIX_DIAGNOSTICS_NONE_DIAGNOSTICS_NONE_LOG_H_

#include <karnix/common/export.h>
#include <karnix/logger/log_callback.h>

#ifdef __cplusplus
extern "C"
{
#endif

#ifndef KE_DIAGNOSTICS_NONE_CREATE_API
#  ifdef KE_DIAGNOSTICS_NONE_CREATE_EXPORT
#    define KE_DIAGNOSTICS_NONE_CREATE_API KE_EXPORT
#  else
#    define KE_DIAGNOSTICS_NONE_CREATE_API KE_IMPORT
#  endif
#endif

/**
 * Sends every line ke_diagnostics_none logs to @p callback, with @p ctx; a NULL callback sends them back to
 * stderr, where they go until this is called. Called once, before the library logs.
 * @param callback [callback,optional] Receives each line.
 * @param ctx [context] Handed to @p callback unchanged.
 */
KE_DIAGNOSTICS_NONE_CREATE_API void ke_diagnostics_none_set_log_callback(ke_log_callback callback, void *ctx);

#ifdef __cplusplus
}
#endif

#endif
