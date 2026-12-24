#ifndef KARNIX_AUDIO_MODULE_AUDIO_MODULE_PARTS_H_
#define KARNIX_AUDIO_MODULE_AUDIO_MODULE_PARTS_H_

#include <karnix/assembly/part.h>
#include <karnix/common/export.h>

#include <stddef.h>

#ifdef __cplusplus
extern "C"
{
#endif

#ifndef KE_AUDIO_MODULE_API
#  ifdef KE_AUDIO_MODULE_EXPORT
#    define KE_AUDIO_MODULE_API KE_EXPORT
#  else
#    define KE_AUDIO_MODULE_API KE_IMPORT
#  endif
#endif

/**
 * Gives the parts ke_audio_module contains: `audio_sources`, providing ke_audio_clips, with the slots `ecs`,
 * `mixer`, `types`, `nodes` and `post_update`, `post_update` the ke_schedule_set its system joins; and `audio_nodes`,
 * providing nothing, with the slot `types`.
 * @param out_count [out] Receives how many parts the returned array holds.
 * @return [borrowed] The parts, valid while the library is loaded.
 */
KE_AUDIO_MODULE_API const ke_part *ke_audio_module_parts(size_t *out_count);

#ifdef __cplusplus
}
#endif

#endif
