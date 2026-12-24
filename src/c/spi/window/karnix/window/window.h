#ifndef KARNIX_WINDOW_WINDOW_H_
#define KARNIX_WINDOW_WINDOW_H_

#include <karnix/result/result.h>

#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C"
{
#endif

    /** The windowing system a window belongs to, which says what the fields of ke_native_window hold. */
    typedef enum ke_native_window_kind
    {
        /** No window of a system. */
        KE_NATIVE_WINDOW_KIND_NONE = 0,
        /** Windows: `window` is the HWND. */
        KE_NATIVE_WINDOW_KIND_WIN32 = 1,
        /** X11: `display` is the Xlib Display and `window` the window's id, as an address-sized value. */
        KE_NATIVE_WINDOW_KIND_XLIB = 2,
        /** Wayland: `display` is the wl_display and `window` the wl_surface. */
        KE_NATIVE_WINDOW_KIND_WAYLAND = 3,
        /** macOS and iOS: `window` is the CAMetalLayer. */
        KE_NATIVE_WINDOW_KIND_METAL_LAYER = 4,
        /** Android: `window` is the ANativeWindow. */
        KE_NATIVE_WINDOW_KIND_ANDROID = 5,
    } ke_native_window_kind;

    /** What a window is to its windowing system, for a renderer to draw on. */
    typedef struct ke_native_window
    {
        /** The windowing system the window belongs to. */
        ke_native_window_kind kind;
        /** The connection to the display server, or NULL where the system has none. */
        void *display;
        /** The window, as `kind` says. */
        void *window;
    } ke_native_window;

    /** [interface] OS-level window abstraction. */
    typedef struct ke_window
    {
        void *handle;

        /** Returns true once the user has requested the window to close. */
        bool (*should_close)(struct ke_window *self);

        /** Processes pending OS events. Call once per frame. */
        void (*poll_events)(struct ke_window *self);

        /**
         * Retrieves the current client-area size in pixels.
         * @param width  [out] Receives the client-area width.
         * @param height [out] Receives the client-area height.
         */
        void (*get_size)(struct ke_window *self, int32_t *width, int32_t *height);

        /**
         * Tells what the window is to its windowing system. The window keeps ownership of what it gives, valid
         * until the window is destroyed.
         * @param out_native [out] Receives the native window; zeroed on failure.
         * @return KE_RESULT_NOT_SUPPORTED when the window belongs to no windowing system.
         */
        ke_result (*get_native_window)(struct ke_window *self, ke_native_window *out_native);
    } ke_window;

    /// [owner]
    typedef struct ke_window_handle
    {
        ke_window *ref;
        void (*destroy)(ke_window *self);
    } ke_window_handle;

/// Setting every window implementation reads, a string: the window's title.
#define KE_WINDOW_SETTING_TITLE "title"
/// Setting every window implementation reads, an integer: the client width in pixels.
#define KE_WINDOW_SETTING_WIDTH "width"
/// Setting every window implementation reads, an integer: the client height in pixels.
#define KE_WINDOW_SETTING_HEIGHT "height"
/// Setting every window implementation reads, a boolean: whether the window covers the primary monitor.
#define KE_WINDOW_SETTING_FULLSCREEN "fullscreen"

#ifdef __cplusplus
}
#endif

#endif
