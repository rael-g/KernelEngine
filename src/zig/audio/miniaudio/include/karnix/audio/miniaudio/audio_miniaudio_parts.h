#ifndef KARNIX_AUDIO_MINIAUDIO_AUDIO_MINIAUDIO_PARTS_H_
#define KARNIX_AUDIO_MINIAUDIO_AUDIO_MINIAUDIO_PARTS_H_

#include <karnix/assembly/part.h>
#include <karnix/common/export.h>

#include <stddef.h>

#ifdef __cplusplus
extern "C"
{
#endif

#ifndef KE_AUDIO_MINIAUDIO_API
#  ifdef KE_AUDIO_MINIAUDIO_EXPORT
#    define KE_AUDIO_MINIAUDIO_API KE_EXPORT
#  else
#    define KE_AUDIO_MINIAUDIO_API KE_IMPORT
#  endif
#endif

/**
 * Gives the parts ke_audio_miniaudio contains: `audio_mixer_miniaudio`, providing ke_audio_mixer, with the slots `io`
 * and `device`, and `audio_device_miniaudio`, providing ke_audio_device.
 * @param out_count [out] Receives how many parts the returned array holds.
 * @return [borrowed] The parts, valid while the library is loaded.
 */
KE_AUDIO_MINIAUDIO_API const ke_part *ke_audio_miniaudio_parts(size_t *out_count);

#ifdef __cplusplus
}
#endif

#endif
