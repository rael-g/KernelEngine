#ifndef KARNIX_FILE_SYSTEM_MOUNTS_FILE_SYSTEM_MOUNTS_LOG_H_
#define KARNIX_FILE_SYSTEM_MOUNTS_FILE_SYSTEM_MOUNTS_LOG_H_

#include <karnix/common/export.h>
#include <karnix/logger/log_callback.h>

#ifdef __cplusplus
extern "C"
{
#endif

#ifndef KE_FILE_SYSTEM_MOUNTS_API
#  ifdef KE_FILE_SYSTEM_MOUNTS_EXPORT
#    define KE_FILE_SYSTEM_MOUNTS_API KE_EXPORT
#  else
#    define KE_FILE_SYSTEM_MOUNTS_API KE_IMPORT
#  endif
#endif

/**
 * Sends every line ke_file_system_mounts logs to @p callback, with @p ctx; a NULL callback sends them back to
 * stderr, where they go until this is called. Called once, before the library logs.
 * @param callback [callback,optional] Receives each line.
 * @param ctx [context] Handed to @p callback unchanged.
 */
KE_FILE_SYSTEM_MOUNTS_API void ke_file_system_mounts_set_log_callback(ke_log_callback callback, void *ctx);

#ifdef __cplusplus
}
#endif

#endif
