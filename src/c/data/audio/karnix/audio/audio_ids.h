#ifndef KARNIX_AUDIO_AUDIO_IDS_H_
#define KARNIX_AUDIO_AUDIO_IDS_H_

#include <stdint.h>

#ifdef __cplusplus
extern "C"
{
#endif

    /** Opaque identifier of a clip loaded by a mixer. 0 is reserved as "invalid". */
    typedef uint32_t ke_audio_clip;
#define KE_AUDIO_CLIP_INVALID ((ke_audio_clip)0)

    /** Opaque identifier of one playback of a clip, owned by a mixer. 0 is reserved as "invalid". */
    typedef uint32_t ke_audio_voice;
#define KE_AUDIO_VOICE_INVALID ((ke_audio_voice)0)

    /** Opaque identifier of a group of voices, owned by a mixer. 0 is the master, the group every other descends from. */
    typedef uint32_t ke_audio_group;
#define KE_AUDIO_GROUP_MASTER ((ke_audio_group)0)

#ifdef __cplusplus
}
#endif

#endif
