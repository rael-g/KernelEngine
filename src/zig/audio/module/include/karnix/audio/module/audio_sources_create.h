#ifndef KARNIX_AUDIO_MODULE_AUDIO_SOURCES_CREATE_H_
#define KARNIX_AUDIO_MODULE_AUDIO_SOURCES_CREATE_H_

#include <karnix/audio/audio_clips.h>
#include <karnix/audio/audio_mixer.h>
#include <karnix/configuration/settings.h>
#include <karnix/framework/node_types.h>
#include <karnix/framework/nodes.h>
#include <karnix/ecs/ecs.h>
#include <karnix/result/result.h>
#include <karnix/assembly/part.h>
#include <karnix/scheduling/schedule.h>
#include <karnix/common/export.h>

#ifndef KE_AUDIO_MODULE_API
#  ifdef KE_AUDIO_MODULE_EXPORT
#    define KE_AUDIO_MODULE_API KE_EXPORT
#  else
#    define KE_AUDIO_MODULE_API KE_IMPORT
#  endif
#endif

#ifdef __cplusplus
extern "C" {
#endif

/**
 * @brief Creates the clips a program names and the module that keeps every ke_audio_source and ke_audio_mixer_group
 *        in agreement with the mixer, its system registered in @p post_update_set of @p post_update. Destroying the
 *        clips unregisters the system, stops every voice, destroys every group and releases every file.
 * @param ecs [borrowed] Resolves the component ids.
 * @param mixer [borrowed] Holds the files, the voices and the groups; must outlive the clips.
 * @param types [borrowed] Registers `KE_AUDIO_EVENT_FINISHED`.
 * @param nodes [borrowed] Raises the event; must outlive the clips.
 * @param post_update [borrowed] Runs the system; must outlive the clips.
 * @param settings [borrowed] Read during the call: `seed`, an integer from 0 to 4294967295, 0 by default, what the
 *        draws of a clip's file, volume and pitch start from.
 * @param out_clips [out] Receives the clips; left zeroed on failure.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null argument, an unknown key or a value out of its range;
 *         KE_RESULT_OUT_OF_MEMORY; or the code of the ecs, the node types or the schedule when it refuses.
 */
KE_AUDIO_MODULE_API ke_result ke_audio_sources_create(
    ke_ecs *ecs, ke_audio_mixer *mixer, ke_node_types *types, ke_nodes *nodes,
    ke_schedule *post_update, ke_schedule_set_id post_update_set, ke_settings *settings,
    ke_audio_clips_handle *out_clips);

#ifdef __cplusplus
}
#endif

#endif
