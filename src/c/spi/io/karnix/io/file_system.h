#ifndef KARNIX_IO_FILE_SYSTEM_H_
#define KARNIX_IO_FILE_SYSTEM_H_

#include <karnix/result/result.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C"
{
#endif

    /**
     * [interface] An open file, read at any offset. Every slot may be called from several threads at once.
     */
    typedef struct ke_file
    {
        void *handle;

        /**
         * Reports the size of the file.
         * @param out_size [out] Receives the size in bytes.
         * @return KE_OK, KE_RESULT_INVALID_ARGUMENT for a null @p out_size, or KE_RESULT_IO.
         */
        ke_result (*size)(struct ke_file *self, uint64_t *out_size);

        /**
         * Reads at an offset, leaving no position behind, so reads of one file from several threads do not
         * interfere.
         * @param offset Where the read starts, in bytes from the start of the file.
         * @param dst [borrowed] Receives the bytes.
         * @param len The number of bytes @p dst holds.
         * @param out_read [out] Receives the number of bytes read, fewer than @p len only at the
         *        end of the file.
         * @return KE_OK, KE_RESULT_INVALID_ARGUMENT for a null @p out_read, or a null @p dst
         *         with a non-zero @p len, KE_RESULT_OUT_OF_MEMORY, or KE_RESULT_IO.
         */
        ke_result (*read_at)(struct ke_file *self, uint64_t offset, void *dst, size_t len, size_t *out_read);
    } ke_file;

    /** [owner] Destroying it closes the file, which is done before the file system it came from is destroyed. */
    typedef struct ke_file_handle
    {
        ke_file *ref;
        void (*destroy)(ke_file *self);
    } ke_file_handle;

    /** What a path names. */
    typedef enum ke_file_kind
    {
        KE_FILE_KIND_FILE      = 1,
        KE_FILE_KIND_DIRECTORY = 2,
        KE_FILE_KIND_OTHER     = 3,
    } ke_file_kind;

    /** What ke_file_system.stat reports about a path. */
    typedef struct ke_file_stat
    {
        /** What the path names. */
        ke_file_kind kind;
        /** Its size in bytes; meaningful for a file only. */
        uint64_t size;
    } ke_file_stat;

    /**
     * Access to the files of one platform. Paths are UTF-8 with '/' as the separator; a
     * relative path is resolved against the root the implementation was created with. Every slot
     * may be called from several threads at once.
     */
    typedef struct ke_file_system
    {
        void *handle;

        /**
         * Opens a file for reading.
         * @param path [borrowed] The file to open.
         * @param out_file [out] Receives the open file; left zeroed on failure.
         * @return KE_OK, KE_RESULT_NOT_FOUND for a path that names nothing,
         *         KE_RESULT_INVALID_ARGUMENT for a null @p path or @p out_file, KE_RESULT_OUT_OF_MEMORY, or KE_RESULT_IO.
         */
        ke_result (*open)(struct ke_file_system *self, const char *path, ke_file_handle *out_file);

        /**
         * Reports what a path names without opening it.
         * @param path [borrowed] The path to inspect.
         * @param out_stat [out] Receives what the path names.
         * @return KE_OK, KE_RESULT_NOT_FOUND for a path that names nothing,
         *         KE_RESULT_INVALID_ARGUMENT for a null @p path or @p out_stat, or KE_RESULT_IO.
         */
        ke_result (*stat)(struct ke_file_system *self, const char *path, ke_file_stat *out_stat);

        /**
         * Writes a whole file in place of what the path held. A failed write leaves the earlier file
         * as it was where the platform replaces a file in one step, and may lose it elsewhere, so a
         * caller that cannot lose a file keeps another copy. The directory must exist.
         * @param path [borrowed] The file to write.
         * @param bytes [borrowed] What the file holds afterwards.
         * @param len The number of bytes in @p bytes.
         * @return KE_OK, KE_RESULT_NOT_FOUND for a directory that does not exist,
         *         KE_RESULT_INVALID_ARGUMENT for a null @p path or @p bytes, KE_RESULT_NOT_SUPPORTED
         *         where the files are read only, or KE_RESULT_IO.
         */
        ke_result (*write_file)(struct ke_file_system *self, const char *path, const void *bytes, size_t len);

    } ke_file_system;

    /// [owner]
    typedef struct ke_file_system_handle
    {
        ke_file_system *ref;
        void (*destroy)(ke_file_system *self);
    } ke_file_system_handle;

#ifdef __cplusplus
}
#endif

#endif
