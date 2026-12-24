#include <stddef.h>
#include <karnix/audio/component_fields.h>
#include <karnix/audio/components.h>
const unsigned long long layout_values[] = {
    sizeof(ke_audio_source),
    offsetof(ke_audio_source, clip),
    offsetof(ke_audio_source, volume),
    offsetof(ke_audio_source, pitch),
    offsetof(ke_audio_source, playing),
    offsetof(ke_audio_source, mixer_group),
    offsetof(ke_audio_source, release),
    sizeof(ke_audio_mixer_group),
    offsetof(ke_audio_mixer_group, group),
    offsetof(ke_audio_mixer_group, volume),
    offsetof(ke_audio_mixer_group, muted),
    0,
};
