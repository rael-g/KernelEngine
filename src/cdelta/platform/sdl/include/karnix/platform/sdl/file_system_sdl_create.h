#ifndef KARNIX_PLATFORM_SDL_FILE_SYSTEM_SDL_CREATE_H_
#define KARNIX_PLATFORM_SDL_FILE_SYSTEM_SDL_CREATE_H_

#include <karnix/common/export.h>
#include <karnix/io/file_system.h>
#include <karnix/memory/allocator.h>

#ifndef KE_PLATFORM_SDL_API
#  ifdef KE_PLATFORM_SDL_EXPORT
#    define KE_PLATFORM_SDL_API KE_EXPORT
#  else
#    define KE_PLATFORM_SDL_API KE_IMPORT
#  endif
#endif

#ifdef __cplusplus
extern "C" {
#endif

/**
 * @brief Creates a file system over the files a game ships with, read only. It waits for SDL's title storage
 *        and keeps it open. A read takes only the bytes it asks for. A path is relative and has no "." or ".." in it.
 * @param allocator [borrowed] Where the file system takes its memory; outlives it.
 * @param root [borrowed,utf8,optional] The directory paths are resolved against; NULL for where the platform puts a
 *        game's files, which is beside the executable on a desktop and the package on Android.
 * @param out_file_system [out] Receives the file system; left zeroed on failure.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p allocator or @p out_file_system; KE_RESULT_NOT_FOUND for a root that names
 *         no directory; KE_RESULT_OUT_OF_MEMORY; KE_RESULT_IO.
 */
KE_PLATFORM_SDL_API ke_result ke_file_system_sdl_title_create(ke_allocator *allocator, const char *root,
                                                              ke_file_system_handle *out_file_system);

/**
 * @brief Creates a file system over the files a game keeps for its player, through SDL's user storage, in the
 *        directory "player" of the place the platform gives the application. A file is read whole into memory when it
 *        is opened. Each call opens the storage, waits until it is ready and
 *        closes it, which is when the platform keeps a write; one that opens none fails with KE_RESULT_IO. Paths
 *        are as ke_file_system_sdl_title_create's.
 * @param allocator [borrowed] Where the file system takes its memory; outlives it.
 * @param organization [borrowed,utf8,optional] Who makes the game.
 * @param application [borrowed,utf8] The game's name, which never changes once players have files under it.
 * @param out_file_system [out] Receives the file system; left zeroed on failure.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p allocator or @p out_file_system or a null or empty @p application;
 *         KE_RESULT_OUT_OF_MEMORY.
 */
KE_PLATFORM_SDL_API ke_result ke_file_system_sdl_user_create(ke_allocator *allocator, const char *organization,
                                                             const char *application,
                                                             ke_file_system_handle *out_file_system);

#ifdef __cplusplus
}
#endif

#endif
