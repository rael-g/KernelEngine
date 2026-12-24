#include <stddef.h>
#include <karnix/audio/audio_device.h>
const unsigned long long layout_values[] = {
    sizeof(ke_audio_device),
    offsetof(ke_audio_device, handle),
    offsetof(ke_audio_device, sample_rate),
    offsetof(ke_audio_device, channels),
    offsetof(ke_audio_device, start),
    offsetof(ke_audio_device, stop),
    sizeof(ke_audio_device_handle),
    offsetof(ke_audio_device_handle, ref),
    offsetof(ke_audio_device_handle, destroy),
    0,
};
