#ifndef KARNIX_RENDER_DEBUG_DRAW_RENDER_DEBUG_DRAW_LOG_H_
#define KARNIX_RENDER_DEBUG_DRAW_RENDER_DEBUG_DRAW_LOG_H_

#include <karnix/common/export.h>
#include <karnix/logger/log_callback.h>

#ifdef __cplusplus
extern "C"
{
#endif

#ifndef KE_RENDER_DEBUG_DRAW_API
#  ifdef KE_RENDER_DEBUG_DRAW_EXPORT
#    define KE_RENDER_DEBUG_DRAW_API KE_EXPORT
#  else
#    define KE_RENDER_DEBUG_DRAW_API KE_IMPORT
#  endif
#endif

/**
 * Sends every line ke_render_debug_draw logs to @p callback, with @p ctx; a NULL callback sends them back to
 * stderr, where they go until this is called. Called once, before the library logs.
 * @param callback [callback,optional] Receives each line.
 * @param ctx [context] Handed to @p callback unchanged.
 */
KE_RENDER_DEBUG_DRAW_API void ke_render_debug_draw_set_log_callback(ke_log_callback callback, void *ctx);

#ifdef __cplusplus
}
#endif

#endif
