#include <stddef.h>
#include <kernel_engine/assembly/composition_source.h>
const unsigned long long layout_values[] = {
    sizeof(ke_composition_source),
    offsetof(ke_composition_source, handle),
    offsetof(ke_composition_source, load),
    sizeof(ke_composition_source_handle),
    offsetof(ke_composition_source_handle, ref),
    offsetof(ke_composition_source_handle, destroy),
    0,
};
