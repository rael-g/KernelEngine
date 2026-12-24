#ifndef KARNIX_MEMORY_ALLOCATOR_C_ALLOCATOR_C_LOG_H_
#define KARNIX_MEMORY_ALLOCATOR_C_ALLOCATOR_C_LOG_H_

#include <karnix/common/export.h>
#include <karnix/logger/log_callback.h>

#ifndef KE_ALLOCATOR_C_API
#  ifdef KE_ALLOCATOR_C_EXPORT
#    define KE_ALLOCATOR_C_API KE_EXPORT
#  else
#    define KE_ALLOCATOR_C_API KE_IMPORT
#  endif
#endif

#ifdef __cplusplus
extern "C" {
#endif

/**
 * Sends every line ke_allocator_c logs to @p callback, with @p ctx; a NULL callback sends them back to
 * stderr, where they go until this is called. Called once, before the library logs.
 * @param callback [callback,optional] Receives each line.
 * @param ctx [context] Handed to @p callback unchanged.
 */
KE_ALLOCATOR_C_API void ke_allocator_c_set_log_callback(ke_log_callback callback, void *ctx);

#ifdef __cplusplus
}
#endif

#endif
