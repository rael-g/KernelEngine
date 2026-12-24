#ifndef KARNIX_AUDIO_NONE_AUDIO_DEVICE_NONE_CREATE_H_
#define KARNIX_AUDIO_NONE_AUDIO_DEVICE_NONE_CREATE_H_

#include <karnix/audio/audio_device.h>
#include <karnix/common/export.h>
#include <karnix/configuration/settings.h>
#include <karnix/scheduling/schedule.h>

#ifndef KE_AUDIO_NONE_API
#  ifdef KE_AUDIO_NONE_EXPORT
#    define KE_AUDIO_NONE_API KE_EXPORT
#  else
#    define KE_AUDIO_NONE_API KE_IMPORT
#  endif
#endif

#ifdef __cplusplus
extern "C" {
#endif

/**
 * @brief Creates a device nobody hears: a system in @p pre_update_set of @p pre_update pulls the samples of the time
 *        the frame covers and drops them, so a sound lasts what it lasts, in frames that are the same on every run.
 * @param pre_update [borrowed] Runs the system; must outlive the device.
 * @param settings [borrowed] Read once: `channels`, an integer from 1 to 32, default 2; `sample_rate`, an integer
 *        from 8000 to 384000, default 48000.
 * @param out_device [out] Receives the device, whose destroy unregisters its system; left zeroed on failure.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null pointer or a setting refused; the code of the schedule that
 *         refused the system; KE_RESULT_OUT_OF_MEMORY.
 */
KE_AUDIO_NONE_API ke_result ke_audio_device_none_create(
    ke_schedule *pre_update, ke_schedule_set_id pre_update_set, ke_settings *settings,
    ke_audio_device_handle *out_device);

#ifdef __cplusplus
}
#endif

#endif
