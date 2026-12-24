#ifndef KARNIX_AUDIO_AUDIO_DEVICE_H_
#define KARNIX_AUDIO_AUDIO_DEVICE_H_

#include <karnix/result/result.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C"
{
#endif

/** Key of the setting every device reads: an integer, how many channels a frame has. */
#define KE_AUDIO_DEVICE_SETTING_CHANNELS "channels"
/** Key of the setting every device reads: an integer, how many frames a second has. */
#define KE_AUDIO_DEVICE_SETTING_SAMPLE_RATE "sample_rate"

    /**
     * Writes the next samples of a source, called by the device on a thread of its choosing, one call at a time.
     * It never waits for anything: a late answer is heard.
     * @param user_data [context] The value given to `start`.
     * @param out_samples [out] Receives @p frame_count frames of the device's channels, interleaved, each sample
     *        in -1..1; every one is written.
     * @param frame_count How many frames the device asks for.
     */
    typedef void (*ke_audio_fill_fn)(void *user_data, float *out_samples, uint32_t frame_count);

    /**
     * [interface] An audio output of the platform. It pulls its samples from one source, in a format that does not
     * change while the device exists.
     */
    typedef struct ke_audio_device
    {
        void *handle;

        /** How many frames a second has. */
        uint32_t (*sample_rate)(struct ke_audio_device *self);

        /** How many channels a frame has. */
        uint32_t (*channels)(struct ke_audio_device *self);

        /**
         * Starts pulling from a source.
         * @param fill [closure:user_data] The source, called until `stop` returns.
         * @param user_data [context] Handed to @p fill unchanged.
         * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p fill; KE_RESULT_ALREADY_EXISTS while another
         *         source is pulled from; KE_RESULT_GENERAL when the platform cannot start the output.
         */
        ke_result (*start)(struct ke_audio_device *self, ke_audio_fill_fn fill, void *user_data);

        /** Stops pulling. Once it returns the source is not called again; a stopped device may be started again. */
        void (*stop)(struct ke_audio_device *self);
    } ke_audio_device;

    /// [owner]
    typedef struct ke_audio_device_handle
    {
        ke_audio_device *ref;
        void (*destroy)(ke_audio_device *self);
    } ke_audio_device_handle;

#ifdef __cplusplus
}
#endif

#endif
