#include <stddef.h>
#include <kernel_engine/audio/component_fields.h>
#include <kernel_engine/audio/components.h>
const unsigned long long layout_values[] = {
    sizeof(ke_sound),
    offsetof(ke_sound, path),
    offsetof(ke_sound, volume),
    offsetof(ke_sound, pitch),
    offsetof(ke_sound, loop),
    offsetof(ke_sound, playing),
    offsetof(ke_sound, release),
    offsetof(ke_sound, clip),
    offsetof(ke_sound, voice),
    0,
};
