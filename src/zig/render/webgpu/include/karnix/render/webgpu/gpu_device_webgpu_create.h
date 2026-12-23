#ifndef KARNIX_RENDER_WEBGPU_GPU_DEVICE_WEBGPU_CREATE_H_
#define KARNIX_RENDER_WEBGPU_GPU_DEVICE_WEBGPU_CREATE_H_

#include <karnix/configuration/settings.h>
#include <karnix/tasks/completion.h>
#include <karnix/result/result.h>
#include <karnix/render/gpu/gpu_device.h>
#include <karnix/common/export.h>

struct ke_async;

#ifndef KE_GPU_WEBGPU_API
#  ifdef KE_GPU_WEBGPU_EXPORT
#    define KE_GPU_WEBGPU_API KE_EXPORT
#  else
#    define KE_GPU_WEBGPU_API KE_IMPORT
#  endif
#endif

#ifdef __cplusplus
extern "C"
{
#endif

/**
 * @brief Creates a ke_gpu_device backed by WebGPU.
 * @param async [borrowed,optional] Runs the compile of create_render_pipeline_async as one of
 *        its operations; NULL compiles synchronously, invoking the callback before returning.
 * @param settings [borrowed] Read once. KE_GPU_DEVICE_SETTING_ENABLE_VALIDATION and
 *        KE_GPU_DEVICE_SETTING_DEBUG_LABELS, each default false.
 * @param out_ready [out] Receives the completion that finishes when the device is ready, already
 *        finished since the device is made before the call returns; the caller releases it. Left
 *        NULL on failure.
 * @param out_device [out] Receives the handle; left zeroed on failure.
 * @return KE_OK, or a failure code; call @c handle.destroy(handle.ref) to release the handle
 *         when done.
 */
KE_GPU_WEBGPU_API ke_result
ke_gpu_device_webgpu_create(struct ke_async *async, ke_settings *settings,
                             ke_completion **out_ready, ke_gpu_device_handle *out_device);

#ifdef __cplusplus
}
#endif

#endif
