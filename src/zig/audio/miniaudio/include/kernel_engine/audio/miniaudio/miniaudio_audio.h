#ifndef KERNEL_ENGINE_AUDIO_MINIAUDIO_MINIAUDIO_AUDIO_H_
#define KERNEL_ENGINE_AUDIO_MINIAUDIO_MINIAUDIO_AUDIO_H_

#include <kernel_engine/audio/audio.h>
#include <kernel_engine/configuration/settings.h>
#include <kernel_engine/io/io.h>

#if defined(_WIN32) || defined(__CYGWIN__)
    #ifdef KE_AUDIO_MINIAUDIO_EXPORT
        #define KE_AUDIO_MINIAUDIO_API __declspec(dllexport)
    #elif defined(KE_AUDIO_MINIAUDIO_STATIC)
        #define KE_AUDIO_MINIAUDIO_API
    #else
        #define KE_AUDIO_MINIAUDIO_API __declspec(dllimport)
    #endif
#else
    #define KE_AUDIO_MINIAUDIO_API __attribute__((visibility("default")))
#endif

#ifdef __cplusplus
extern "C" {
#endif

/**
 * @brief Creates a ke_audio backend for the audio output device, reading each sound file through
 *        @p io and decoding it from memory.
 * @param io [borrowed] The io it reads through; borrowed for the lifetime of the backend.
 * @param settings [borrowed] Read once. `device`, a string, `default` for the machine's output device or `none`
 *        for no device, default `default`: with none, a voice that does not loop reaches its end the first time
 *        it is asked whether it plays, which is how a run with no sound hardware plays its sounds out; `channels`
 *        and `sample_rate`, integers, the format the backend mixes in when `device` is `none`, defaults 2 and 48000.
 * @param out_audio [out] Receives the backend; left zeroed on failure.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p io, @p settings or @p out_audio, an unknown key, a wrong type or an out-of-range value; KE_RESULT_OUT_OF_MEMORY;
 *         KE_RESULT_GENERAL when the audio engine cannot start.
 */
KE_AUDIO_MINIAUDIO_API ke_result ke_audio_miniaudio_create(ke_io *io, ke_settings *settings, ke_audio_handle *out_audio);

#ifdef __cplusplus
}
#endif

#endif
