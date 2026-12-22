#ifndef KERNEL_ENGINE_AUDIO_SOUND_IDS_H_
#define KERNEL_ENGINE_AUDIO_SOUND_IDS_H_

#include <stdint.h>

#ifdef __cplusplus
extern "C"
{
#endif

    /** Opaque sound identifier owned by an audio backend. 0 is reserved as "invalid". */
    typedef uint32_t ke_audio_sound;
#define KE_AUDIO_SOUND_INVALID ((ke_audio_sound)0)

    /** Opaque identifier of one playback of a sound, owned by an audio backend. 0 is reserved as "invalid". */
    typedef uint32_t ke_audio_voice;
#define KE_AUDIO_VOICE_INVALID ((ke_audio_voice)0)

#ifdef __cplusplus
}
#endif

#endif
