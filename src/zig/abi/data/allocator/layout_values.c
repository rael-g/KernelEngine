#include <stddef.h>
#include <karnix/memory/allocator.h>
const unsigned long long layout_values[] = {
    sizeof(ke_allocator),
    offsetof(ke_allocator, handle),
    offsetof(ke_allocator, alloc),
    offsetof(ke_allocator, resize),
    offsetof(ke_allocator, free),
    sizeof(ke_allocator_handle),
    offsetof(ke_allocator_handle, ref),
    offsetof(ke_allocator_handle, destroy),
    0,
};
