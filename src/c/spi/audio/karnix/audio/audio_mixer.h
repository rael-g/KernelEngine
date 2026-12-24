#ifndef KARNIX_AUDIO_AUDIO_MIXER_H_
#define KARNIX_AUDIO_AUDIO_MIXER_H_

#include <karnix/audio/audio_ids.h>
#include <karnix/result/result.h>
#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C"
{
#endif

    /** [value] How a voice starts. */
    typedef struct ke_audio_voice_desc
    {
        /** The clip played. */
        ke_audio_clip  clip;
        /** The group the voice is heard through. */
        ke_audio_group group;
        /** Linear gain, finite and not negative; 1 is the recorded volume. */
        float          volume;
        /** Playback rate, finite and positive; 1 is the recorded pitch. */
        float          pitch;
        /** Balance from -1, left, to 1, right; 0 is the centre. */
        float          pan;
        /** Seconds, finite and not negative, between the start and the first sample heard. */
        float          delay;
        /** Seconds, finite and not negative, over which the voice rises from silence to its volume. */
        float          fade_in;
        /** Plays the clip again from its beginning each time it ends, until the voice is stopped. */
        bool           loop;
    } ke_audio_voice_desc;

    /**
     * [interface] Loads clips and mixes their voices into the device it was created with. A voice is heard
     * through a group, and a group through its parent up to the master.
     * Every slot is called by one thread at a time, from a system body or the host; the samples are mixed on the
     * device's thread, which none of them waits for.
     */
    typedef struct ke_audio_mixer
    {
        void *handle;

        /**
         * Loads a clip whole for repeated playback; the format is detected from the file. A path loaded before gives
         * the same clip with one more reference.
         * @param path [borrowed,utf8] The audio file, read through the io the mixer was created with.
         * @param out_clip [out] Receives the clip; KE_AUDIO_CLIP_INVALID on failure.
         * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p path or @p out_clip;
         *         KE_RESULT_PENDING while the file is read on a thread that may not wait for it,
         *         a later call with the same path collecting it;
         *         KE_RESULT_NOT_FOUND when the file cannot be opened or is not audio; KE_RESULT_OUT_OF_MEMORY.
         */
        ke_result (*load_clip)(struct ke_audio_mixer *self, const char *path, ke_audio_clip *out_clip);

        /** Gives back one reference on a clip, unloaded with its last voice; safe on KE_AUDIO_CLIP_INVALID. */
        void (*unload_clip)(struct ke_audio_mixer *self, ke_audio_clip clip);

        /**
         * Starts a new playback of a clip, independent of every other playback of it.
         * The voice holds a reference on the clip until it is stopped.
         * @param desc [borrowed] How the voice starts.
         * @param out_voice [out] Receives the voice; KE_AUDIO_VOICE_INVALID on failure.
         * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p desc or @p out_voice, KE_AUDIO_CLIP_INVALID or a
         *         value out of its range; KE_RESULT_NOT_FOUND for a clip or a group the mixer does not hold;
         *         KE_RESULT_OUT_OF_MEMORY; KE_RESULT_GENERAL when the mixer cannot start it.
         */
        ke_result (*voice_start)(struct ke_audio_mixer *self, const ke_audio_voice_desc *desc, ke_audio_voice *out_voice);

        /**
         * Stops a voice and releases it, along with its reference on the clip: the voice is unknown once this
         * returns, though it is heard until its fade ends. Safe on KE_AUDIO_VOICE_INVALID.
         * @param fade_out Seconds over which it falls to silence; zero, or a value that is not finite and
         *        positive, stops it at once.
         */
        void (*voice_stop)(struct ke_audio_mixer *self, ke_audio_voice voice, float fade_out);

        /** True from the start of the voice, its delay included, until it reaches its end; false for an unknown voice. */
        bool (*voice_playing)(struct ke_audio_mixer *self, ke_audio_voice voice);

        /**
         * Where in the clip the voice is.
         * @param out_seconds [out] Receives the seconds from the beginning of the clip at its recorded pitch.
         * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p out_seconds; KE_RESULT_NOT_FOUND.
         */
        ke_result (*voice_position)(struct ke_audio_mixer *self, ke_audio_voice voice, float *out_seconds);

        /**
         * Changes the volume of a voice being heard.
         * @param volume As in ke_audio_voice_desc.
         * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a value out of its range; KE_RESULT_NOT_FOUND.
         */
        ke_result (*voice_set_volume)(struct ke_audio_mixer *self, ke_audio_voice voice, float volume);

        /**
         * Changes the pitch of a voice being heard.
         * @param pitch As in ke_audio_voice_desc.
         * @return As `voice_set_volume`.
         */
        ke_result (*voice_set_pitch)(struct ke_audio_mixer *self, ke_audio_voice voice, float pitch);

        /**
         * Changes the balance of a voice being heard.
         * @param pan As in ke_audio_voice_desc.
         * @return As `voice_set_volume`.
         */
        ke_result (*voice_set_pan)(struct ke_audio_mixer *self, ke_audio_voice voice, float pan);

        /**
         * Moves a voice being heard to another group.
         * @return KE_OK; KE_RESULT_NOT_FOUND for a voice or a group the mixer does not hold.
         */
        ke_result (*voice_set_group)(struct ke_audio_mixer *self, ke_audio_voice voice, ke_audio_group group);

        /**
         * Creates a group at volume 1, not muted.
         * @param parent The group it is heard through.
         * @param out_group [out] Receives the group; KE_AUDIO_GROUP_MASTER on failure.
         * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p out_group; KE_RESULT_NOT_FOUND for a parent the
         *         mixer does not hold; KE_RESULT_OUT_OF_MEMORY; KE_RESULT_GENERAL when the mixer cannot create it.
         */
        ke_result (*group_create)(struct ke_audio_mixer *self, ke_audio_group parent, ke_audio_group *out_group);

        /** Destroys a group; its voices and its child groups pass to its parent. Ignores the master and an unknown group. */
        void (*group_destroy)(struct ke_audio_mixer *self, ke_audio_group group);

        /**
         * Moves a group under another.
         * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for the master, or a parent that is the group or descends from
         *         it; KE_RESULT_NOT_FOUND for a group the mixer does not hold.
         */
        ke_result (*group_set_parent)(struct ke_audio_mixer *self, ke_audio_group group, ke_audio_group parent);

        /**
         * Sets the gain applied to everything heard through a group, the master included.
         * @param volume Linear gain, finite and not negative.
         * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a value out of its range; KE_RESULT_NOT_FOUND.
         */
        ke_result (*group_set_volume)(struct ke_audio_mixer *self, ke_audio_group group, float volume);

        /**
         * Silences a group, the master included, or gives it back the volume it had; its voices go on meanwhile.
         * @return KE_OK; KE_RESULT_NOT_FOUND.
         */
        ke_result (*group_set_muted)(struct ke_audio_mixer *self, ke_audio_group group, bool muted);
    } ke_audio_mixer;

    /// [owner]
    typedef struct ke_audio_mixer_handle
    {
        ke_audio_mixer *ref;
        void (*destroy)(ke_audio_mixer *self);
    } ke_audio_mixer_handle;

#ifdef __cplusplus
}
#endif

#endif
