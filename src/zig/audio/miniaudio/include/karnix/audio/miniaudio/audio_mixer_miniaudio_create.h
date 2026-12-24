#ifndef KARNIX_AUDIO_MINIAUDIO_AUDIO_MIXER_MINIAUDIO_CREATE_H_
#define KARNIX_AUDIO_MINIAUDIO_AUDIO_MIXER_MINIAUDIO_CREATE_H_

#include <karnix/audio/audio_device.h>
#include <karnix/audio/audio_mixer.h>
#include <karnix/common/export.h>
#include <karnix/io/io.h>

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
 * @brief Creates a mixer over miniaudio's engine, reading each file through @p io and decoding it from memory:
 *        WAV, FLAC, MP3 and Ogg Vorbis. It mixes in the format of @p device and is its source until destroyed.
 * @param io [borrowed] Reads the files; must outlive the mixer.
 * @param device [borrowed] Pulls the samples; must outlive the mixer.
 * @param out_mixer [out] Receives the mixer; left zeroed on failure.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null pointer; KE_RESULT_OUT_OF_MEMORY; KE_RESULT_GENERAL when
 *         miniaudio cannot start; the device's code when it refuses the source.
 */
KE_AUDIO_MINIAUDIO_API ke_result ke_audio_mixer_miniaudio_create(
    ke_io *io, ke_audio_device *device, ke_audio_mixer_handle *out_mixer);

#ifdef __cplusplus
}
#endif

#endif
