#ifndef KARNIX_FILE_SYSTEM_MOUNTS_FILE_SYSTEM_MOUNT_H_
#define KARNIX_FILE_SYSTEM_MOUNTS_FILE_SYSTEM_MOUNT_H_

#include <karnix/io/file_system.h>

#ifdef __cplusplus
extern "C"
{
#endif

/** [bag] A file system and the paths it answers for. */
typedef struct ke_file_system_mount
{
    /** [borrowed,utf8] What a path begins with to be this mount's, as "res://"; it is cut before the file system sees
     *  the path. "" takes every path. */
    const char *prefix;
    /** [borrowed] The file system, which outlives the one made over it. */
    ke_file_system *file_system;
} ke_file_system_mount;

#ifdef __cplusplus
}
#endif

#endif
