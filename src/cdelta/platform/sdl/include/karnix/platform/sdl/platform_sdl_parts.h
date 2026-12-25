#ifndef KARNIX_PLATFORM_SDL_PLATFORM_SDL_PARTS_H_
#define KARNIX_PLATFORM_SDL_PLATFORM_SDL_PARTS_H_

#include <karnix/assembly/part.h>
#include <karnix/common/export.h>

#include <stddef.h>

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
 * Gives the parts ke_platform_sdl contains: `audio_device_sdl`, providing ke_audio_device, and
 * `window_sdl`, providing ke_window. Both take one ke_allocator.
 * @param out_count [out] Receives how many parts the returned array holds.
 * @return [borrowed] The parts, valid while the library is loaded.
 */
KE_PLATFORM_SDL_API const ke_part *ke_platform_sdl_parts(size_t *out_count);

#ifdef __cplusplus
}
#endif

#endif
