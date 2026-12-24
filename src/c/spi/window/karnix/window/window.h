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

    /** What happened to a window, or to the program through it. */
    typedef enum ke_window_event
    {
        /** The window started receiving the keyboard. */
        KE_WINDOW_EVENT_FOCUS_GAINED = 1,
        /** The window stopped receiving the keyboard. */
        KE_WINDOW_EVENT_FOCUS_LOST = 2,
        /** The system is taking the program off the screen; it may be ended without another event. */
        KE_WINDOW_EVENT_SUSPENDED = 3,
        /** The program is on the screen again. */
        KE_WINDOW_EVENT_RESUMED = 4,
        /** The system asks the program to free the memory it can. */
        KE_WINDOW_EVENT_LOW_MEMORY = 5,
    } ke_window_event;

    /** How a window occupies the screen. */
    typedef enum ke_window_screen_mode
    {
        /** A window among the others, of the size its settings ask. */
        KE_WINDOW_SCREEN_MODE_WINDOWED = 0,
        /** Covers its monitor at the resolution the desktop has. */
        KE_WINDOW_SCREEN_MODE_BORDERLESS = 1,
        /** Takes its monitor for itself, at the resolution its settings ask or the closest the monitor has. */
        KE_WINDOW_SCREEN_MODE_EXCLUSIVE = 2,
    } ke_window_screen_mode;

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

        /**
         * Moves the oldest pending events, as many as the buffer holds, out of the queue poll_events fills; the
         * rest stay queued for the next call. Must run on the thread that calls poll_events.
         * @param out_events [out,array_of:capacity] Receives the drained events, oldest first.
         * @param capacity Maximum number of events to write.
         * @return Number of events written.
         */
        uint32_t (*drain_events)(struct ke_window *self, ke_window_event *out_events, uint32_t capacity);

        /** Returns how many pixels the system draws for each unit of its interface, 1 on a screen of plain density. */
        float (*get_scale)(struct ke_window *self);

        /**
         * Changes how the window occupies the screen. Must run on the thread that calls poll_events.
         * @param mode The screen mode to change to.
         * @return KE_RESULT_NOT_SUPPORTED when the system does not offer the mode, leaving the window as it was.
         */
        ke_result (*set_screen_mode)(struct ke_window *self, ke_window_screen_mode mode);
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
/// Setting every window implementation reads, a string: how the window occupies the screen when it opens,
/// "windowed", "borderless" or "exclusive".
#define KE_WINDOW_SETTING_SCREEN_MODE "screen_mode"

#ifdef __cplusplus
}
#endif

#endif
