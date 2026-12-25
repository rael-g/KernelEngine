#include <stddef.h>
#include <karnix/io/file_system.h>
const unsigned long long layout_values[] = {
    sizeof(ke_file_stat),
    offsetof(ke_file_stat, kind),
    offsetof(ke_file_stat, size),
    sizeof(ke_file),
    offsetof(ke_file, handle),
    offsetof(ke_file, size),
    offsetof(ke_file, read_at),
    sizeof(ke_file_handle),
    offsetof(ke_file_handle, ref),
    offsetof(ke_file_handle, destroy),
    sizeof(ke_file_system),
    offsetof(ke_file_system, handle),
    offsetof(ke_file_system, open),
    offsetof(ke_file_system, stat),
    offsetof(ke_file_system, write_file),
    sizeof(ke_file_system_handle),
    offsetof(ke_file_system_handle, ref),
    offsetof(ke_file_system_handle, destroy),
    0,
};
