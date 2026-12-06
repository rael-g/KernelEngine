#ifndef KERNEL_ENGINE_RENDER_GPU_GPU_RENDER_TARGET_H_
#define KERNEL_ENGINE_RENDER_GPU_GPU_RENDER_TARGET_H_

#include <kernel_engine/result/result.h>
#include <kernel_engine/render/gpu/gpu_device.h>

#ifdef __cplusplus
extern "C"
{
#endif

/// The surface a frame is drawn into. A frame is one acquire followed, once the frame's command
/// buffers were submitted, by one present.
typedef struct ke_gpu_render_target
{
    void *handle;

    /// Begins a frame and writes the view to draw into, owned by the target and valid until
    /// present. Succeeds writing KE_GPU_INVALID_HANDLE when the target has nothing to draw into
    /// this frame, and fails writing it when acquiring failed.
    /// @param out_view [out] Receives the view.
    ke_result (*acquire)(struct ke_gpu_render_target *self, ke_gpu_texture_view *out_view);

    /// Ends the frame begun by acquire. Fails with KE_RESULT_INVALID_ARGUMENT when no frame is
    /// acquired.
    ke_result (*present)(struct ke_gpu_render_target *self);

    /// Size in pixels of the view the last acquire returned, or of the next one before any acquire.
    void (*size)(struct ke_gpu_render_target *self, uint32_t *out_width, uint32_t *out_height);

    /// Texel format of every view acquire returns.
    ke_gpu_texture_format (*format)(struct ke_gpu_render_target *self);

    /// Reads back a frame the target presented. The first call asks the next present to copy its
    /// frame and answers KE_RESULT_PENDING; each later call answers KE_RESULT_PENDING until the copy
    /// completes, then writes the pixels and answers KE_OK. No frame is copied unless asked, and a
    /// request is answered once. The pixels are the rows of the frame from the top, each exactly
    /// width times the texel size of format bytes, with the width and height size reports.
    /// @param out_pixels [out,array_of:capacity] Receives the pixels.
    /// @param capacity Bytes available at out_pixels.
    /// @param out_size [out] Receives the byte size of the image once the copy completed, and
    ///        also when capacity is too small.
    /// @return KE_OK when the pixels were written, KE_RESULT_PENDING while the copy has not
    ///         completed, KE_RESULT_OUT_OF_MEMORY when capacity is smaller than the image,
    ///         KE_RESULT_NOT_SUPPORTED when the target is one a frame is not read back from, or its
    ///         format has no texel size here.
    ke_result (*read)(struct ke_gpu_render_target *self, uint8_t *out_pixels, size_t capacity, size_t *out_size);
} ke_gpu_render_target;

/// [owner]
typedef struct ke_gpu_render_target_handle
{
    ke_gpu_render_target *ref;
    void (*destroy)(ke_gpu_render_target *self);
} ke_gpu_render_target_handle;

/** How presented frames reach the screen. */
typedef enum ke_gpu_present_mode
{
    /** Each frame waits for the display's vertical blank; no tearing. */
    KE_GPU_PRESENT_MODE_FIFO = 0,
    /** The newest frame replaces the one waiting for the blank; no tearing, no waiting. */
    KE_GPU_PRESENT_MODE_MAILBOX = 1,
    /** Frames are shown at once and may tear. */
    KE_GPU_PRESENT_MODE_IMMEDIATE = 2,
} ke_gpu_present_mode;


/// Setting every render target presenting to a window reads, a string: how presented frames reach the
/// screen, "fifo", "mailbox" or "immediate", as ke_gpu_present_mode names them.
#define KE_GPU_RENDER_TARGET_SETTING_PRESENT_MODE "present_mode"

#ifdef __cplusplus
}
#endif

#endif
