#ifndef KARNIX_RENDER_DEBUG_DRAW_DEBUG_DRAW_CREATE_H_
#define KARNIX_RENDER_DEBUG_DRAW_DEBUG_DRAW_CREATE_H_

#include <karnix/result/result.h>
#include <karnix/configuration/settings.h>
#include <karnix/diagnostics/debug_draw.h>
#include <karnix/render/frame.h>
#include <karnix/render/scene_resolve.h>
#include <karnix/render/service/render_service.h>
#include <karnix/render/gpu/gpu_device.h>
#include <karnix/render/camera.h>
#include <karnix/scheduling/schedule.h>
#include <karnix/tasks/job_system.h>

#if defined(_WIN32) || defined(__CYGWIN__)
    #ifdef KE_RENDER_DEBUG_DRAW_EXPORT
        #define KE_RENDER_DEBUG_DRAW_API __declspec(dllexport)
    #elif defined(KE_RENDER_DEBUG_DRAW_STATIC)
        #define KE_RENDER_DEBUG_DRAW_API
    #else
        #define KE_RENDER_DEBUG_DRAW_API __declspec(dllimport)
    #endif
#else
    #define KE_RENDER_DEBUG_DRAW_API __attribute__((visibility("default")))
#endif

#ifdef __cplusplus
extern "C"
{
#endif

    /// Makes the debug draw, which keeps a buffer for each worker of @p job_system and whose system, in
    /// @p render_queue_set of @p render_queue, declares at KE_RENDER_STAGE_OVERLAY the pass that draws what the
    /// buffers hold over the frame's output, then ages it by the time of the frame. Primitives added while that
    /// system runs are drawn the next frame. A world primitive is seen through the first camera of the render world;
    /// with none, only the screen primitives are seen. Every argument but @p settings and @p out_debug_draw must
    /// outlive the debug draw.
    /// @param settings [borrowed] Read once: `line_capacity` and `triangle_capacity`, integers, how many vertices
    ///        of each kind a worker's buffer takes, defaults 8192 and 16384; `circle_segments`, an integer, how many
    ///        segments a circle has, default 24.
    /// @param out_debug_draw [out] Receives the debug draw, whose destroy unregisters its system; left zeroed on failure.
    /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a NULL pointer, a job system with no worker slot, or a setting
    ///         refused; the code of the GPU object that could not be made, or of the schedule that refused the
    ///         system; KE_RESULT_OUT_OF_MEMORY.
    KE_RENDER_DEBUG_DRAW_API ke_result ke_render_debug_draw_create(
        ke_render_service *service, ke_gpu_device *device, ke_render_frame *frame, ke_render_scene_resolve *scene,
        ke_render_camera *camera, ke_job_system *job, ke_schedule *render_queue, ke_schedule_set_id render_queue_set,
        ke_settings *settings, ke_debug_draw_handle *out_debug_draw);

#ifdef __cplusplus
}
#endif

#endif
