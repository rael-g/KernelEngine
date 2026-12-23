#ifndef KARNIX_DIAGNOSTICS_DEBUG_DRAW_H_
#define KARNIX_DIAGNOSTICS_DEBUG_DRAW_H_

#include <karnix/math/math.h>
#include <karnix/result/result.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/// Where the positions of a primitive are measured.
typedef enum ke_debug_space {
    /// World units, seen through the camera of the frame.
    KE_DEBUG_SPACE_WORLD = 0,
    /// Pixels of the frame's output, the origin at its top left corner and y growing down; the z of a position
    /// and the rotation of a box are ignored.
    KE_DEBUG_SPACE_SCREEN = 1,
} ke_debug_space;

/// [value] How a primitive looks and how long it stays.
typedef struct ke_debug_style {
    /// Red, green, blue and alpha, each in [0, 1].
    ke_vec4        color;
    /// Seconds the primitive stays drawn after the frame it was added in; zero draws it for that one frame.
    float          duration;
    ke_debug_space space;
} ke_debug_style;

/// [interface] Draws primitives over the frame in immediate mode: a primitive is added where code runs and is gone
/// when its duration ends, with nothing created or destroyed by the caller. Every slot is callable from any job and
/// from the thread that created the job system, into a buffer of the calling thread, and takes no lock. The `none`
/// implementation accepts every call and draws nothing.
typedef struct ke_debug_draw {
    void *handle;

    /// Adds a segment.
    /// @param from Where the segment starts.
    /// @param to Where it ends.
    /// @param style [borrowed] Colour, duration and space.
    /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p style; KE_RESULT_NOT_SUPPORTED from a thread the
    ///         implementation has no buffer for; KE_RESULT_OUT_OF_MEMORY when the buffer of the calling
    ///         thread is full, the primitive dropped.
    ke_result (*line)(struct ke_debug_draw *self, ke_vec3 from, ke_vec3 to, const ke_debug_style *style);

    /// Adds the edges of a box.
    /// @param center The middle of the box.
    /// @param half_extents Half of its size along each of its own axes.
    /// @param rotation The turn of its axes.
    /// @param style [borrowed] Colour, duration and space.
    /// @return As `line`.
    ke_result (*box)(struct ke_debug_draw *self, ke_vec3 center, ke_vec3 half_extents, ke_quat rotation, const ke_debug_style *style);

    /// Adds the three great circles of a sphere.
    /// @param center The middle of the sphere.
    /// @param radius Its radius.
    /// @param style [borrowed] Colour, duration and space.
    /// @return As `line`.
    ke_result (*sphere)(struct ke_debug_draw *self, ke_vec3 center, float radius, const ke_debug_style *style);

    /// Adds a capsule: the sphere of @p radius around every point of the segment from @p a to @p b.
    /// @param a One end of the axis.
    /// @param b The other end of the axis.
    /// @param radius The radius around the axis.
    /// @param style [borrowed] Colour, duration and space.
    /// @return As `line`.
    ke_result (*capsule)(struct ke_debug_draw *self, ke_vec3 a, ke_vec3 b, float radius, const ke_debug_style *style);

    /// Adds a segment with a head at its end.
    /// @param from Where the arrow starts.
    /// @param to Where its head is.
    /// @param head_size The length of the head's strokes, in the units of @p style's space.
    /// @param style [borrowed] Colour, duration and space.
    /// @return As `line`.
    ke_result (*arrow)(struct ke_debug_draw *self, ke_vec3 from, ke_vec3 to, float head_size, const ke_debug_style *style);

    /// Adds a line of text in the diagnostics font, which has the printable ASCII characters only; any other byte
    /// draws as a blank cell.
    /// @param position Where the top left corner of the first character is; a world position is projected and the
    ///        text faces the screen.
    /// @param height The height of a character in pixels, in either space.
    /// @param text [borrowed,utf8] Copied by the call; a line feed starts a new line under the first.
    /// @param style [borrowed] Colour, duration and space.
    /// @return As `line`, for a null @p text too.
    ke_result (*text)(struct ke_debug_draw *self, ke_vec3 position, float height, const char *text, const ke_debug_style *style);
} ke_debug_draw;

/// [owner]
typedef struct ke_debug_draw_handle {
    ke_debug_draw *ref;
    void (*destroy)(ke_debug_draw *self);
} ke_debug_draw_handle;

#ifdef __cplusplus
}
#endif

#endif
