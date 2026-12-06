#ifndef KERNEL_ENGINE_RENDER_TEXTURE_TARGET_GPU_RENDER_TARGET_TEXTURE_CREATE_H_
#define KERNEL_ENGINE_RENDER_TEXTURE_TARGET_GPU_RENDER_TARGET_TEXTURE_CREATE_H_

#include <kernel_engine/configuration/settings.h>
#include <kernel_engine/result/result.h>
#include <kernel_engine/render/gpu/gpu_device.h>
#include <kernel_engine/render/gpu/gpu_render_target.h>

#if defined(_WIN32) || defined(__CYGWIN__)
    #ifdef KE_GPU_RENDER_TARGET_TEXTURE_EXPORT
        #define KE_GPU_RENDER_TARGET_TEXTURE_API __declspec(dllexport)
    #elif defined(KE_GPU_RENDER_TARGET_TEXTURE_STATIC)
        #define KE_GPU_RENDER_TARGET_TEXTURE_API
    #else
        #define KE_GPU_RENDER_TARGET_TEXTURE_API __declspec(dllimport)
    #endif
#else
    #define KE_GPU_RENDER_TARGET_TEXTURE_API __attribute__((visibility("default")))
#endif

#ifdef __cplusplus
extern "C"
{
#endif

/// Setting of the texture render target, an integer: the width in pixels of the texture it creates.
#define KE_GPU_RENDER_TARGET_TEXTURE_SETTING_WIDTH "width"
/// Setting of the texture render target, an integer: the height in pixels of the texture it creates.
#define KE_GPU_RENDER_TARGET_TEXTURE_SETTING_HEIGHT "height"
/// Setting of the texture render target, a string: the texel format of the texture it creates,
/// "rgba8_unorm", "rgba8_srgb", "bgra8_unorm", "rgba16_float" or "rgba32_float".
#define KE_GPU_RENDER_TARGET_TEXTURE_SETTING_FORMAT "format"

/**
 * @brief Creates a render target whose every frame draws into a texture of its own, so a frame can be
 *        read back from the target once it was presented, with no window.
 * @param device Borrowed, must outlive the target.
 * @param settings [borrowed] Read once. KE_GPU_RENDER_TARGET_TEXTURE_SETTING_WIDTH,
 *        KE_GPU_RENDER_TARGET_TEXTURE_SETTING_HEIGHT and KE_GPU_RENDER_TARGET_TEXTURE_SETTING_FORMAT.
 * @param out_target [out] Receives the handle; left zeroed on failure.
 * @return KE_OK, or on failure: KE_RESULT_INVALID_ARGUMENT for a NULL device or settings or a setting
 *         refused, the device's code when it cannot create the texture, or KE_RESULT_OUT_OF_MEMORY.
 */
KE_GPU_RENDER_TARGET_TEXTURE_API ke_result
ke_gpu_render_target_texture_create(ke_gpu_device *device, ke_settings *settings,
                                    ke_gpu_render_target_handle *out_target);

#ifdef __cplusplus
}
#endif

#endif
