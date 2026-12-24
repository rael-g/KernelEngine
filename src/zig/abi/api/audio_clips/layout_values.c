#include <stddef.h>
#include <karnix/audio/audio_clips.h>
const unsigned long long layout_values[] = {
    sizeof(ke_audio_clip_desc),
    offsetof(ke_audio_clip_desc, files),
    offsetof(ke_audio_clip_desc, file_count),
    offsetof(ke_audio_clip_desc, volume_min),
    offsetof(ke_audio_clip_desc, volume_max),
    offsetof(ke_audio_clip_desc, pitch_min),
    offsetof(ke_audio_clip_desc, pitch_max),
    offsetof(ke_audio_clip_desc, loop),
    sizeof(ke_audio_clips),
    offsetof(ke_audio_clips, handle),
    offsetof(ke_audio_clips, create),
    offsetof(ke_audio_clips, remove),
    sizeof(ke_audio_clips_handle),
    offsetof(ke_audio_clips_handle, ref),
    offsetof(ke_audio_clips_handle, destroy),
    0,
};
