#ifndef KARNIX_AUDIO_COMPONENTS_H_
#define KARNIX_AUDIO_COMPONENTS_H_

#include <karnix/ecs/variant.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C"
{
#endif

    typedef enum ke_audio_release
    {
        KE_AUDIO_RELEASE_KEEP      = 0, /**< The node stays when its clip ends, ready to play again. */
        KE_AUDIO_RELEASE_WHEN_DONE = 1, /**< The node is destroyed when its clip ends. */
    } ke_audio_release;

    /// [table]
    /// [node:AudioSource]
    /// One playback of an audio clip, heard the same wherever the listener is. The source plays while @ref playing
    /// is set: setting it starts the clip from its beginning, clearing it stops the clip, and the clip reaching its
    /// end clears it and raises `KE_AUDIO_EVENT_FINISHED`. Two sources of the same clip play at once, each on its
    /// own.
    typedef struct ke_audio_source
    {
        /// [utf8] The name of the clip, read when the source starts.
        ke_name          clip;
        float            volume; ///< [default:1] Linear gain, zero or more, heard as it changes.
        float            pitch; ///< [default:1] Playback rate, greater than zero, heard as it changes; 1 is the recorded pitch.
        bool             playing;
        /// [utf8] The `group` of the mixer group the source is heard through; the master when empty, or until a group
        /// of that name exists.
        ke_name          mixer_group;
        /// What happens to the node when its clip ends.
        ke_audio_release release;
    } ke_audio_source;

    /// [table]
    /// [node:AudioMixerGroup]
    /// A group of sources heard together. A group whose parent node is a group is heard through it, any other
    /// through the master. Its sources and its child groups pass to its parent when the node goes.
    typedef struct ke_audio_mixer_group
    {
        /// [utf8] The name sources reach the group by, apart from the node's own. Of two groups with one name, the
        /// first is the one reached.
        ke_name group;
        float   volume; ///< [default:1] Linear gain, zero or more.
        bool    muted;
    } ke_audio_mixer_group;

#ifdef __cplusplus
}
#endif

/// The name of the event raised to a source that stopped by itself, without data: its clip ended, or could not be
/// played. A source that is released when done is destroyed instead of being told.
#define KE_AUDIO_EVENT_FINISHED "audio.finished"
/// The name the `audio_source` component is registered under.
#define KE_PART_NAME_AUDIO_SOURCE "audio_source"
/// The name the `audio_mixer_group` component is registered under.
#define KE_PART_NAME_AUDIO_MIXER_GROUP "audio_mixer_group"

#endif
