#include <stddef.h>
#include <karnix/window/window.h>
const unsigned long long layout_values[] = {
    sizeof(ke_native_window),
    offsetof(ke_native_window, kind),
    offsetof(ke_native_window, display),
    offsetof(ke_native_window, window),
    sizeof(ke_window),
    offsetof(ke_window, handle),
    offsetof(ke_window, should_close),
    offsetof(ke_window, poll_events),
    offsetof(ke_window, get_size),
    offsetof(ke_window, get_native_window),
    offsetof(ke_window, drain_events),
    offsetof(ke_window, get_scale),
    offsetof(ke_window, set_screen_mode),
    sizeof(ke_window_handle),
    offsetof(ke_window_handle, ref),
    offsetof(ke_window_handle, destroy),
    0,
};
