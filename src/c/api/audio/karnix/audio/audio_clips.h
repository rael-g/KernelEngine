#ifndef KARNIX_AUDIO_AUDIO_CLIPS_H_
#define KARNIX_AUDIO_AUDIO_CLIPS_H_

#include <karnix/result/result.h>
#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C"
{
#endif

    /// What an audio clip plays. Each time a source starts it, one of the files is drawn, and a volume and a pitch
    /// within their ranges, which multiply the source's own.
    typedef struct ke_audio_clip_desc
    {
        /// [array_of:file_count] The audio files, each path resolved against the project's directory.
        const char *const *files;
        uint32_t           file_count;
        float              volume_min; ///< Linear gain, zero or more.
        float              volume_max;
        float              pitch_min; ///< Playback rate, greater than zero; 1 is the recorded pitch.
        float              pitch_max;
        /// Plays the drawn file again from its beginning each time it ends, until the source is stopped.
        bool               loop;
    } ke_audio_clip_desc;

    /**
     * The clips audio sources play, made by a program under the names the sources give.
     */
    typedef struct ke_audio_clips
    {
        void *handle;

        /**
         * Creates an immutable clip under a name and starts reading its files, which stay in memory until the clip is
         * removed. A source that plays the clip before they are read waits for them.
         * @param name [utf8] The clip's name, which no other clip holds.
         * @param desc What the clip plays, copied.
         * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null argument, no file, a null path or a range that is
         *         reversed, not finite or out of its bounds; KE_RESULT_ALREADY_EXISTS for a name a clip holds;
         *         KE_RESULT_NOT_FOUND for a file already known to be missing or not to be audio; or
         *         KE_RESULT_OUT_OF_MEMORY.
         */
        ke_result (*create)(struct ke_audio_clips *self, const char *name, const ke_audio_clip_desc *desc);

        /**
         * Removes the clip under a name, which is free at once. A source already playing it is heard to its end.
         * @param name [utf8] The clip's name.
         * @return KE_OK, KE_RESULT_INVALID_ARGUMENT for a null name, or KE_RESULT_NOT_FOUND.
         */
        ke_result (*remove)(struct ke_audio_clips *self, const char *name);
    } ke_audio_clips;

    /// [owner]
    typedef struct ke_audio_clips_handle
    {
        ke_audio_clips *ref;
        void (*destroy)(ke_audio_clips *self);
    } ke_audio_clips_handle;

#ifdef __cplusplus
}
#endif

#endif
