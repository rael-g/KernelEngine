#include <stddef.h>
#include <kernel_engine/configuration/configuration_source.h>
const unsigned long long layout_values[] = {
    sizeof(ke_configuration_source),
    offsetof(ke_configuration_source, handle),
    offsetof(ke_configuration_source, load),
    sizeof(ke_configuration_source_handle),
    offsetof(ke_configuration_source_handle, ref),
    offsetof(ke_configuration_source_handle, destroy),
    0,
};
