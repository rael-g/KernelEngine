#ifndef KARNIX_PLATFORM_SDL_AUDIO_DEVICE_SDL_CREATE_H_
#define KARNIX_PLATFORM_SDL_AUDIO_DEVICE_SDL_CREATE_H_

#include <karnix/audio/audio_device.h>
#include <karnix/common/export.h>
#include <karnix/configuration/settings.h>
#include <karnix/memory/allocator.h>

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
 * @brief Opens the machine's default output through SDL, which pulls the samples on a thread of its own and
 *        converts them to what the output takes.
 * @param allocator [borrowed] Where the device takes its memory; outlives it.
 * @param settings [borrowed] Read once: `channels`, an integer from 1 to 32, default 2; `sample_rate`, an integer
 *        from 8000 to 384000, default 48000.
 * @param out_device [out] Receives the device; left zeroed on failure.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null pointer or a setting refused; KE_RESULT_OUT_OF_MEMORY;
 *         KE_RESULT_GENERAL when the machine has no output that opens.
 */
KE_PLATFORM_SDL_API ke_result ke_audio_device_sdl_create(ke_allocator *allocator, ke_settings *settings,
                                                         ke_audio_device_handle *out_device);

#ifdef __cplusplus
}
#endif

#endif
