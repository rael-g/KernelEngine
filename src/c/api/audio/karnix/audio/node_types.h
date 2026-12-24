#ifndef KARNIX_AUDIO_NODE_TYPES_H_
#define KARNIX_AUDIO_NODE_TYPES_H_

#include <karnix/audio/component_fields.h>
#include <karnix/framework/node_types.h>

/// An audio source node is born at full volume and its clip's recorded pitch.
static const ke_audio_source ke_audio_source_node_initial = { .volume = 1.0f, .pitch = 1.0f };
/// A mixer group node is born at full volume.
static const ke_audio_mixer_group ke_audio_mixer_group_node_initial = { .volume = 1.0f };

/// The components of the audio source node type and how they are born.
static const ke_node_with ke_audio_source_node_with[] = { { &ke_audio_source_desc, &ke_audio_source_node_initial }, { NULL, NULL } };
/// The components of the mixer group node type and how they are born.
static const ke_node_with ke_audio_mixer_group_node_with[] = { { &ke_audio_mixer_group_desc, &ke_audio_mixer_group_node_initial }, { NULL, NULL } };

/// The node types audio's components make, for a host to register through `register_type`.
static const ke_node_type_desc ke_audio_node_types[] = {
    { .name = "audio_source", .with = ke_audio_source_node_with },
    { .name = "audio_mixer_group", .with = ke_audio_mixer_group_node_with },
};

/// The number of entries in `ke_audio_node_types`.
#define KE_AUDIO_NODE_TYPE_COUNT 2

#endif
