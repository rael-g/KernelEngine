#ifndef KARNIX_MEMORY_ALLOCATOR_H_
#define KARNIX_MEMORY_ALLOCATOR_H_

#include <karnix/result/result.h>

#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

/// [interface] Where an implementation takes the memory it keeps. Whoever is given one gives back to it every block it
/// took. Every slot may be called from several threads at once, and a block may be given back on another thread than
/// the one that took it.
typedef struct ke_allocator {
    void *handle;

    /// Takes a block, whose bytes hold nothing in particular.
    /// @param size Its size in bytes, at least one.
    /// @param alignment What its address is a multiple of; a power of two.
    /// @param out_block [out] Receives the block; null on failure.
    /// @return KE_OK, KE_RESULT_INVALID_ARGUMENT for a null @p out_block, a zero @p size or an @p alignment that is
    ///         no power of two, or KE_RESULT_OUT_OF_MEMORY.
    ke_result (*alloc)(struct ke_allocator *self, size_t size, size_t alignment, void **out_block);

    /// Changes the size of a block, which may move it; it keeps its bytes up to the smaller of the two sizes.
    /// @param block [borrowed] A block of this allocator; invalid afterwards, and untouched on failure.
    /// @param old_size The size it has.
    /// @param new_size The size it gets, at least one.
    /// @param alignment The alignment it was taken with.
    /// @param out_block [out] Receives the block where it is now; null on failure.
    /// @return As alloc, and KE_RESULT_INVALID_ARGUMENT for a null @p block.
    ke_result (*resize)(struct ke_allocator *self, void *block, size_t old_size, size_t new_size, size_t alignment,
                        void **out_block);

    /// Gives a block back. A null @p block is ignored.
    /// @param block [borrowed] A block of this allocator; invalid afterwards.
    /// @param size The size it has.
    void (*free)(struct ke_allocator *self, void *block, size_t size);
} ke_allocator;

/// [owner] Destroyed after everything that was given the allocator.
typedef struct ke_allocator_handle {
    ke_allocator *ref;
    void (*destroy)(ke_allocator *self);
} ke_allocator_handle;

#ifdef __cplusplus
}
#endif

#endif
