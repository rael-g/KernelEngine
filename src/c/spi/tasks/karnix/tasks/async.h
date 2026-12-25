#ifndef KARNIX_TASKS_ASYNC_H_
#define KARNIX_TASKS_ASYNC_H_

#include <karnix/tasks/completion.h>
#include <karnix/result/result.h>
#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct ke_async ke_async;
typedef struct ke_async_ctx ke_async_ctx;

/// [interface] What an operation sees while it runs.
typedef struct ke_async_ctx {
    void *handle;
    /// Whether the operation was cancelled; the body returns early when it sees true.
    bool (*cancelled)(ke_async_ctx *self);
} ke_async_ctx;

/// The body of an operation, called exactly once for every submit that succeeded: CPU work that may
/// span frames. It does not block in a system call; reading or writing a file is `ke_io`'s. It is the
/// last use of @p data, and the operation's completion finishes after it returns.
/// @param data   [context] Forwarded from submit.
/// @param status KE_OK to do the work. Any other: the work will not be done, and the body only gives
///               back what @p data holds; KE_RESULT_CANCELLED when it was cancelled before it started
///               or the system was destroyed while it waited, or the reason it could not start.
/// @param ctx  The cancellation.
/// @param dep_results [array_of:dep_count] What each dependency finished with, in the order they were given;
///                    none when @p status is not KE_OK.
/// @param dep_count How many dependencies the operation was given.
/// @return KE_OK, or the code the operation failed with, which its completion carries. Ignored when
///         @p status is not KE_OK, which the completion carries instead.
typedef ke_result (*ke_async_fn)(void *data, ke_result status, ke_async_ctx *ctx, const ke_result *dep_results, uint32_t dep_count);

/// [interface] Runs CPU work that tolerates latency and may span frames, beside the frame.
typedef struct ke_async {
    void *handle;

    /// Runs @p fn once every dependency finished. When this fails, @p fn is never called. Callable from
    /// any thread.
    /// @param label [utf8,nullable] Names the operation in profiles and logs; copied.
    /// @param fn [closure:data] The body.
    /// @param data [borrowed] Forwarded to @p fn unchanged.
    /// @param deps [borrowed,array_of:dep_count] Completions of any origin.
    /// @param out_completion [out] Receives the operation's completion, which the caller releases.
    /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p fn, @p out_completion, or a null
    ///         dependency; KE_RESULT_OUT_OF_MEMORY, also when the queue for other threads is full.
    ke_result (*submit)(ke_async *self, const char *label, ke_async_fn fn, void *data,
                        ke_completion *const *deps, uint32_t dep_count,
                        ke_completion **out_completion);

    /// Asks the operation behind @p completion to stop: the body of one not
    /// started is given KE_RESULT_CANCELLED, one running sees cancelled. Callable from any thread.
    /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a completion this system did not give.
    ke_result (*cancel)(ke_async *self, ke_completion *completion);

    /// Advances the work submitted from other threads and the work that waits on completions of
    /// another origin; called by the thread that created the system, which does nothing from any
    /// other. Doing nothing is a valid answer.
    void (*drain)(ke_async *self);
} ke_async;

/// [owner]
typedef struct ke_async_handle {
    ke_async *ref;
    void (*destroy)(ke_async *self);
} ke_async_handle;

/// Setting every async system reads, an integer: the worker threads besides the creating thread; 0
/// runs every operation on the creating thread when it drains.
#define KE_ASYNC_SETTING_WORKER_COUNT "worker_count"

#ifdef __cplusplus
}
#endif

#endif
