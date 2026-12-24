#ifndef KARNIX_AUDIO_COMPONENT_FIELDS_H_
#define KARNIX_AUDIO_COMPONENT_FIELDS_H_

#include <karnix/ecs/component_field.h>
#include <karnix/ecs/ecs.h>
#include <karnix/audio/components.h>
#include <stdalign.h>
#include <stddef.h>
#include <stdint.h>

/// The fields of `ke_audio_source` a scene or the game writes by name: each name, kind, place, size, default
/// and, for an enumeration, its value names.
static const ke_component_field ke_audio_source_fields[] = {
    { "clip", KE_VARIANT_NAME, offsetof(ke_audio_source, clip), sizeof(ke_name), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "volume", KE_VARIANT_FLOAT, offsetof(ke_audio_source, volume), sizeof(((ke_audio_source *)0)->volume), { KE_VARIANT_FLOAT, { .f = 1.0 } }, NULL, 0 },
    { "pitch", KE_VARIANT_FLOAT, offsetof(ke_audio_source, pitch), sizeof(((ke_audio_source *)0)->pitch), { KE_VARIANT_FLOAT, { .f = 1.0 } }, NULL, 0 },
    { "playing", KE_VARIANT_BOOL, offsetof(ke_audio_source, playing), sizeof(((ke_audio_source *)0)->playing), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "mixer_group", KE_VARIANT_NAME, offsetof(ke_audio_source, mixer_group), sizeof(ke_name), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "release", KE_VARIANT_INT, offsetof(ke_audio_source, release), sizeof(((ke_audio_source *)0)->release), { KE_VARIANT_NULL, { 0 } }, (const char *const[]){ "keep", "when_done" }, 2 },
    { 0 },
};

/// How `ke_audio_source` is registered: its name, size, alignment and field table.
static const ke_component_desc ke_audio_source_desc = { KE_PART_NAME_AUDIO_SOURCE, sizeof(ke_audio_source), alignof(ke_audio_source), ke_audio_source_fields };

/// The fields of `ke_audio_mixer_group` a scene or the game writes by name.
static const ke_component_field ke_audio_mixer_group_fields[] = {
    { "group", KE_VARIANT_NAME, offsetof(ke_audio_mixer_group, group), sizeof(ke_name), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { "volume", KE_VARIANT_FLOAT, offsetof(ke_audio_mixer_group, volume), sizeof(((ke_audio_mixer_group *)0)->volume), { KE_VARIANT_FLOAT, { .f = 1.0 } }, NULL, 0 },
    { "muted", KE_VARIANT_BOOL, offsetof(ke_audio_mixer_group, muted), sizeof(((ke_audio_mixer_group *)0)->muted), { KE_VARIANT_NULL, { 0 } }, NULL, 0 },
    { 0 },
};

/// How `ke_audio_mixer_group` is registered: its name, size, alignment and field table.
static const ke_component_desc ke_audio_mixer_group_desc = { KE_PART_NAME_AUDIO_MIXER_GROUP, sizeof(ke_audio_mixer_group), alignof(ke_audio_mixer_group), ke_audio_mixer_group_fields };

#endif
