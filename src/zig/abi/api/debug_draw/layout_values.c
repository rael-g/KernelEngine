#include <stddef.h>
#include <karnix/diagnostics/debug_draw.h>
const unsigned long long layout_values[] = {
    sizeof(ke_debug_style),
    offsetof(ke_debug_style, color),
    offsetof(ke_debug_style, duration),
    offsetof(ke_debug_style, space),
    sizeof(ke_debug_draw),
    offsetof(ke_debug_draw, handle),
    offsetof(ke_debug_draw, line),
    offsetof(ke_debug_draw, box),
    offsetof(ke_debug_draw, sphere),
    offsetof(ke_debug_draw, capsule),
    offsetof(ke_debug_draw, arrow),
    offsetof(ke_debug_draw, text),
    sizeof(ke_debug_draw_handle),
    offsetof(ke_debug_draw_handle, ref),
    offsetof(ke_debug_draw_handle, destroy),
    0,
};
