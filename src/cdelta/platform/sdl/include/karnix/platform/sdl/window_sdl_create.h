#ifndef KARNIX_PLATFORM_SDL_WINDOW_SDL_CREATE_H_
#define KARNIX_PLATFORM_SDL_WINDOW_SDL_CREATE_H_

#include <karnix/common/export.h>
#include <karnix/configuration/settings.h>
#include <karnix/memory/allocator.h>
#include <karnix/window/window.h>

#ifndef KE_PLATFORM_SDL_API
#  ifdef KE_PLATFORM_SDL_EXPORT
#    define KE_PLATFORM_SDL_API KE_EXPORT
#  else
#    define KE_PLATFORM_SDL_API KE_IMPORT
#  endif
#endif

#ifdef __cplusplus
extern "C" {
#endif

/**
 * @brief Opens a window through SDL, on the windowing system SDL picks for the machine. It draws nothing itself.
 * @param allocator [borrowed] Where the window takes its memory; outlives it.
 * @param settings [borrowed] Read once: `title`, a text, default "Karnix"; `width` and `height`, integers from 1 to
 *        16384, default 1280 and 720; `screen_mode`, "windowed", "borderless" or "exclusive", default "windowed".
 * @param out_window [out] Receives the window; left zeroed on failure.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null pointer or a setting refused; KE_RESULT_OUT_OF_MEMORY;
 *         KE_RESULT_NOT_SUPPORTED when the screen cannot take the mode; KE_RESULT_GENERAL when no window opens.
 */
KE_PLATFORM_SDL_API ke_result ke_window_sdl_create(ke_allocator *allocator, ke_settings *settings,
                                                   ke_window_handle *out_window);

#ifdef __cplusplus
}
#endif

#endif
