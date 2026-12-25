#ifndef KARNIX_PLATFORM_SDL_PLATFORM_SDL_LOG_H_
#define KARNIX_PLATFORM_SDL_PLATFORM_SDL_LOG_H_

#include <karnix/common/export.h>
#include <karnix/logger/log_callback.h>

#ifdef __cplusplus
extern "C"
{
#endif

#ifndef KE_PLATFORM_SDL_API
#  ifdef KE_PLATFORM_SDL_EXPORT
#    define KE_PLATFORM_SDL_API KE_EXPORT
#  else
#    define KE_PLATFORM_SDL_API KE_IMPORT
#  endif
#endif

/**
 * Sends every line ke_platform_sdl logs to @p callback, with @p ctx; a NULL callback sends them back to
 * stderr, where they go until this is called. Called once, before the library logs.
 * @param callback [callback,optional] Receives each line.
 * @param ctx [context] Handed to @p callback unchanged.
 */
KE_PLATFORM_SDL_API void ke_platform_sdl_set_log_callback(ke_log_callback callback, void *ctx);

#ifdef __cplusplus
}
#endif

#endif
