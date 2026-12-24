#ifndef KARNIX_AUDIO_MINIAUDIO_AUDIO_DEVICE_MINIAUDIO_CREATE_H_
#define KARNIX_AUDIO_MINIAUDIO_AUDIO_DEVICE_MINIAUDIO_CREATE_H_

#include <karnix/audio/audio_device.h>
#include <karnix/common/export.h>
#include <karnix/configuration/settings.h>

#ifndef KE_AUDIO_MINIAUDIO_API
#  ifdef KE_AUDIO_MINIAUDIO_EXPORT
#    define KE_AUDIO_MINIAUDIO_API KE_EXPORT
#  else
#    define KE_AUDIO_MINIAUDIO_API KE_IMPORT
#  endif
#endif

#ifdef __cplusplus
extern "C" {
#endif

/**
 * @brief Opens the machine's default output through miniaudio, which pulls the samples on a thread of its own and
 *        converts them to what the output takes.
 * @param settings [borrowed] Read once: `channels`, an integer from 1 to 32, default 2; `sample_rate`, an integer
 *        from 8000 to 384000, default 48000.
 * @param out_device [out] Receives the device; left zeroed on failure.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null pointer or a setting refused; KE_RESULT_OUT_OF_MEMORY;
 *         KE_RESULT_GENERAL when the machine has no output that opens.
 */
KE_AUDIO_MINIAUDIO_API ke_result ke_audio_device_miniaudio_create(ke_settings *settings, ke_audio_device_handle *out_device);

#ifdef __cplusplus
}
#endif

#endif
