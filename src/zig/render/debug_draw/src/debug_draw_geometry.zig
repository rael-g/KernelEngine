//! The geometry of the debug primitives: each one becomes line segments or triangles of vertices that the pass
//! draws as they are, in a buffer that belongs to one worker.

const std = @import("std");
const font = @import("debug_draw_font.zig");

/// One vertex as the pass uploads it. `anchor` is a world position, or a pixel position when `offset[2]` is 1;
/// `offset[0]` and `offset[1]` are added in pixels after the anchor is projected, which is how text keeps its size
/// in either space.
pub const Vertex = extern struct {
    anchor: [3]f32,
    offset: [3]f32,
    color: [4]f32,
};

/// How a primitive looks: its colour, the seconds it stays after the frame it was added in, and whether its
/// positions are pixels of the output.
pub const Style = struct {
    color: [4]f32,
    duration: f32,
    screen: bool,
};

/// What a buffer has taken so far, to give back what a primitive that did not fit had taken.
pub const Mark = struct { lines: usize, triangles: usize };

const Vec = [3]f32;
const Quat = [4]f32;

/// The vertices one worker has added and that have not expired. `lines` holds two vertices per segment and
/// `triangles` three per triangle; `line_life` and `triangle_life` hold, for each vertex, the seconds its primitive
/// has left. Only the worker that owns a buffer adds to it; the pass reads and expires it when no worker is
/// adding.
pub const Buffer = struct {
    lines: std.ArrayList(Vertex) = .empty,
    line_life: std.ArrayList(f32) = .empty,
    triangles: std.ArrayList(Vertex) = .empty,
    triangle_life: std.ArrayList(f32) = .empty,
    line_capacity: usize,
    triangle_capacity: usize,
    segments: u32,

    pub fn deinit(self: *Buffer, gpa: std.mem.Allocator) void {
        self.lines.deinit(gpa);
        self.line_life.deinit(gpa);
        self.triangles.deinit(gpa);
        self.triangle_life.deinit(gpa);
    }

    pub fn mark(self: *const Buffer) Mark {
        return .{ .lines = self.lines.items.len, .triangles = self.triangles.items.len };
    }

    pub fn rollback(self: *Buffer, to: Mark) void {
        self.lines.shrinkRetainingCapacity(to.lines);
        self.line_life.shrinkRetainingCapacity(to.lines);
        self.triangles.shrinkRetainingCapacity(to.triangles);
        self.triangle_life.shrinkRetainingCapacity(to.triangles);
    }

    fn vertex(anchor: Vec, offset: [2]f32, style: Style) Vertex {
        return .{ .anchor = anchor, .offset = .{ offset[0], offset[1], if (style.screen) 1 else 0 }, .color = style.color };
    }

    fn segment(self: *Buffer, gpa: std.mem.Allocator, a: Vec, b: Vec, style: Style) error{OutOfMemory}!void {
        if (self.lines.items.len + 2 > self.line_capacity) return error.OutOfMemory;
        try self.lines.ensureUnusedCapacity(gpa, 2);
        try self.line_life.ensureUnusedCapacity(gpa, 2);
        self.lines.appendAssumeCapacity(vertex(a, .{ 0, 0 }, style));
        self.lines.appendAssumeCapacity(vertex(b, .{ 0, 0 }, style));
        self.line_life.appendNTimesAssumeCapacity(style.duration, 2);
    }

    fn quad(self: *Buffer, gpa: std.mem.Allocator, anchor: Vec, min: [2]f32, max: [2]f32, style: Style) error{OutOfMemory}!void {
        if (self.triangles.items.len + 6 > self.triangle_capacity) return error.OutOfMemory;
        try self.triangles.ensureUnusedCapacity(gpa, 6);
        try self.triangle_life.ensureUnusedCapacity(gpa, 6);
        const corners = [6][2]f32{ .{ min[0], min[1] }, .{ max[0], min[1] }, .{ max[0], max[1] }, .{ min[0], min[1] }, .{ max[0], max[1] }, .{ min[0], max[1] } };
        for (corners) |corner| self.triangles.appendAssumeCapacity(vertex(anchor, corner, style));
        self.triangle_life.appendNTimesAssumeCapacity(style.duration, 6);
    }

    fn arc(self: *Buffer, gpa: std.mem.Allocator, center: Vec, x_axis: Vec, y_axis: Vec, radius: f32, from: f32, to: f32, style: Style) error{OutOfMemory}!void {
        const n = self.segments;
        var previous = onArc(center, x_axis, y_axis, radius, from);
        var i: u32 = 1;
        while (i <= n) : (i += 1) {
            const t = from + (to - from) * @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n));
            const next = onArc(center, x_axis, y_axis, radius, t);
            try self.segment(gpa, previous, next, style);
            previous = next;
        }
    }

    fn finish(self: *Buffer, taken: Mark, result: error{OutOfMemory}!void) error{OutOfMemory}!void {
        result catch |err| {
            self.rollback(taken);
            return err;
        };
    }

    /// Adds a segment, all of it or nothing.
    pub fn line(self: *Buffer, gpa: std.mem.Allocator, a: Vec, b: Vec, style: Style) error{OutOfMemory}!void {
        return self.finish(self.mark(), self.segment(gpa, a, b, style));
    }

    /// Adds the twelve edges of a box, or the four sides of a rectangle on the screen, where the rotation does not
    /// turn it.
    pub fn box(self: *Buffer, gpa: std.mem.Allocator, center: Vec, half: Vec, rotation: Quat, style: Style) error{OutOfMemory}!void {
        return self.finish(self.mark(), self.boxEdges(gpa, center, half, rotation, style));
    }

    fn boxEdges(self: *Buffer, gpa: std.mem.Allocator, center: Vec, half: Vec, rotation: Quat, style: Style) error{OutOfMemory}!void {
        if (style.screen) {
            const lo = Vec{ center[0] - half[0], center[1] - half[1], 0 };
            const hi = Vec{ center[0] + half[0], center[1] + half[1], 0 };
            const corners = [4]Vec{ lo, .{ hi[0], lo[1], 0 }, hi, .{ lo[0], hi[1], 0 } };
            for (0..4) |i| try self.segment(gpa, corners[i], corners[(i + 1) % 4], style);
            return;
        }
        var corners: [8]Vec = undefined;
        for (&corners, 0..) |*corner, i| {
            const local = Vec{
                if (i & 1 == 0) -half[0] else half[0],
                if (i & 2 == 0) -half[1] else half[1],
                if (i & 4 == 0) -half[2] else half[2],
            };
            corner.* = add(center, rotate(rotation, local));
        }
        for (0..8) |i| {
            for ([3]usize{ 1, 2, 4 }) |bit| {
                if (i & bit == 0) try self.segment(gpa, corners[i], corners[i | bit], style);
            }
        }
    }

    /// Adds the three great circles of a sphere, or one circle on the screen.
    pub fn sphere(self: *Buffer, gpa: std.mem.Allocator, center: Vec, radius: f32, style: Style) error{OutOfMemory}!void {
        return self.finish(self.mark(), self.sphereCircles(gpa, center, radius, style));
    }

    fn sphereCircles(self: *Buffer, gpa: std.mem.Allocator, center: Vec, radius: f32, style: Style) error{OutOfMemory}!void {
        const tau = std.math.tau;
        try self.arc(gpa, center, .{ 1, 0, 0 }, .{ 0, 1, 0 }, radius, 0, tau, style);
        if (style.screen) return;
        try self.arc(gpa, center, .{ 0, 1, 0 }, .{ 0, 0, 1 }, radius, 0, tau, style);
        try self.arc(gpa, center, .{ 1, 0, 0 }, .{ 0, 0, 1 }, radius, 0, tau, style);
    }

    /// Adds a capsule: the two lines along each side of its axis, a ring where each cap begins and the two half
    /// circles that close each cap; on the screen, the two sides and a half circle at each end.
    pub fn capsule(self: *Buffer, gpa: std.mem.Allocator, a: Vec, b: Vec, radius: f32, style: Style) error{OutOfMemory}!void {
        return self.finish(self.mark(), self.capsuleEdges(gpa, a, b, radius, style));
    }

    fn capsuleEdges(self: *Buffer, gpa: std.mem.Allocator, a: Vec, b: Vec, radius: f32, style: Style) error{OutOfMemory}!void {
        const axis = sub(b, a);
        if (length(axis) <= std.math.floatEps(f32)) return self.sphereCircles(gpa, a, radius, style);
        const d = normalize(axis);
        const u, const v = if (style.screen) .{ Vec{ -d[1], d[0], 0 }, Vec{ 0, 0, 1 } } else perpendicular(d);
        const pi = std.math.pi;
        const sides = [2]Vec{ u, scale(u, -1) };
        for (sides) |side| try self.segment(gpa, add(a, scale(side, radius)), add(b, scale(side, radius)), style);
        if (!style.screen) {
            for ([2]Vec{ v, scale(v, -1) }) |side| try self.segment(gpa, add(a, scale(side, radius)), add(b, scale(side, radius)), style);
            try self.arc(gpa, a, u, v, radius, 0, std.math.tau, style);
            try self.arc(gpa, b, u, v, radius, 0, std.math.tau, style);
            try self.arc(gpa, b, u, d, radius, 0, pi, style);
            try self.arc(gpa, b, v, d, radius, 0, pi, style);
            try self.arc(gpa, a, u, scale(d, -1), radius, 0, pi, style);
            try self.arc(gpa, a, v, scale(d, -1), radius, 0, pi, style);
            return;
        }
        try self.arc(gpa, b, u, d, radius, 0, pi, style);
        try self.arc(gpa, a, u, scale(d, -1), radius, 0, pi, style);
    }

    /// Adds a segment and the strokes of its head at its end: four around the direction, two on the screen.
    pub fn arrow(self: *Buffer, gpa: std.mem.Allocator, from: Vec, to: Vec, head: f32, style: Style) error{OutOfMemory}!void {
        return self.finish(self.mark(), self.arrowStrokes(gpa, from, to, head, style));
    }

    fn arrowStrokes(self: *Buffer, gpa: std.mem.Allocator, from: Vec, to: Vec, head: f32, style: Style) error{OutOfMemory}!void {
        try self.segment(gpa, from, to, style);
        const axis = sub(to, from);
        if (length(axis) <= std.math.floatEps(f32)) return;
        const d = normalize(axis);
        const u, const v = if (style.screen) .{ Vec{ -d[1], d[0], 0 }, Vec{ 0, 0, 0 } } else perpendicular(d);
        const back = add(to, scale(d, -head));
        const spread = head * 0.5;
        try self.segment(gpa, to, add(back, scale(u, spread)), style);
        try self.segment(gpa, to, add(back, scale(u, -spread)), style);
        if (style.screen) return;
        try self.segment(gpa, to, add(back, scale(v, spread)), style);
        try self.segment(gpa, to, add(back, scale(v, -spread)), style);
    }

    /// Adds the text as one rectangle for each run of set cells of a row of each character. A line feed starts a
    /// line under the first; a byte the font lacks is a blank cell.
    pub fn text(self: *Buffer, gpa: std.mem.Allocator, position: Vec, height: f32, message: []const u8, style: Style) error{OutOfMemory}!void {
        return self.finish(self.mark(), self.textQuads(gpa, position, height, message, style));
    }

    fn textQuads(self: *Buffer, gpa: std.mem.Allocator, position: Vec, height: f32, message: []const u8, style: Style) error{OutOfMemory}!void {
        const cell = height / @as(f32, @floatFromInt(font.cell_count));
        var x: f32 = 0;
        var y: f32 = 0;
        for (message) |c| {
            if (c == '\n') {
                x = 0;
                y += height;
                continue;
            }
            if (font.glyph(c)) |rows| {
                for (rows, 0..) |row, r| {
                    var column: u32 = 0;
                    while (column < font.cell_count) {
                        if (row >> @intCast(column) & 1 == 0) {
                            column += 1;
                            continue;
                        }
                        const start = column;
                        while (column < font.cell_count and row >> @intCast(column) & 1 == 1) column += 1;
                        const top = y + cell * @as(f32, @floatFromInt(r));
                        try self.quad(gpa, position, .{ x + cell * @as(f32, @floatFromInt(start)), top }, .{ x + cell * @as(f32, @floatFromInt(column)), top + cell }, style);
                    }
                }
            }
            x += height;
        }
    }

    /// Takes away what has been drawn the frames it was meant to be, and ages the rest by `dt`. A primitive added
    /// with a duration of zero is drawn once.
    pub fn expire(self: *Buffer, dt: f32) void {
        expireList(Vertex, &self.lines, &self.line_life, 2, dt);
        expireList(Vertex, &self.triangles, &self.triangle_life, 6, dt);
    }
};

fn expireList(comptime T: type, items: *std.ArrayList(T), life: *std.ArrayList(f32), group: usize, dt: f32) void {
    var kept: usize = 0;
    var i: usize = 0;
    while (i < items.items.len) : (i += group) {
        const remaining = life.items[i];
        if (remaining <= 0) continue;
        for (0..group) |k| {
            items.items[kept + k] = items.items[i + k];
            life.items[kept + k] = remaining - dt;
        }
        kept += group;
    }
    items.shrinkRetainingCapacity(kept);
    life.shrinkRetainingCapacity(kept);
}

fn onArc(center: Vec, x_axis: Vec, y_axis: Vec, radius: f32, angle: f32) Vec {
    return add(center, add(scale(x_axis, radius * @cos(angle)), scale(y_axis, radius * @sin(angle))));
}

fn add(a: Vec, b: Vec) Vec {
    return .{ a[0] + b[0], a[1] + b[1], a[2] + b[2] };
}

fn sub(a: Vec, b: Vec) Vec {
    return .{ a[0] - b[0], a[1] - b[1], a[2] - b[2] };
}

fn scale(a: Vec, s: f32) Vec {
    return .{ a[0] * s, a[1] * s, a[2] * s };
}

fn cross(a: Vec, b: Vec) Vec {
    return .{ a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0] };
}

fn length(a: Vec) f32 {
    return @sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2]);
}

fn normalize(a: Vec) Vec {
    return scale(a, 1 / length(a));
}

fn perpendicular(d: Vec) [2]Vec {
    const reference = if (@abs(d[1]) < 0.99) Vec{ 0, 1, 0 } else Vec{ 1, 0, 0 };
    const u = normalize(cross(d, reference));
    return .{ u, cross(d, u) };
}

fn rotate(q: Quat, v: Vec) Vec {
    const u = Vec{ q[0], q[1], q[2] };
    const t = scale(cross(u, v), 2);
    return add(add(v, scale(t, q[3])), cross(u, t));
}

const testing = std.testing;
const allocator = testing.allocator;

const world = Style{ .color = .{ 1, 0, 0, 1 }, .duration = 0, .screen = false };
const on_screen = Style{ .color = .{ 0, 1, 0, 1 }, .duration = 0, .screen = true };
const identity = Quat{ 0, 0, 0, 1 };

fn fresh() Buffer {
    return .{ .line_capacity = 4096, .triangle_capacity = 4096, .segments = 8 };
}

test "a line is two vertices carrying the colour and the space of its style" {
    var b = fresh();
    defer b.deinit(allocator);
    try b.line(allocator, .{ 0, 0, 0 }, .{ 1, 2, 3 }, world);
    try testing.expectEqual(@as(usize, 2), b.lines.items.len);
    try testing.expectEqual([3]f32{ 1, 2, 3 }, b.lines.items[1].anchor);
    try testing.expectEqual([4]f32{ 1, 0, 0, 1 }, b.lines.items[0].color);
    try testing.expectEqual(@as(f32, 0), b.lines.items[0].offset[2]);
    try b.line(allocator, .{ 0, 0, 0 }, .{ 1, 1, 0 }, on_screen);
    try testing.expectEqual(@as(f32, 1), b.lines.items[2].offset[2]);
}

test "a box is twelve edges whose ends are its corners, turned by its rotation" {
    var b = fresh();
    defer b.deinit(allocator);
    try b.box(allocator, .{ 1, 0, 0 }, .{ 1, 2, 3 }, identity, world);
    try testing.expectEqual(@as(usize, 24), b.lines.items.len);
    for (b.lines.items) |v| {
        try testing.expect(@abs(v.anchor[0] - 1) == 1);
        try testing.expect(@abs(v.anchor[1]) == 2);
        try testing.expect(@abs(v.anchor[2]) == 3);
    }
    var turned = fresh();
    defer turned.deinit(allocator);
    const quarter = @sqrt(0.5);
    try turned.box(allocator, .{ 0, 0, 0 }, .{ 1, 2, 3 }, .{ 0, 0, quarter, quarter }, world);
    for (turned.lines.items) |v| {
        try testing.expectApproxEqAbs(@as(f32, 2), @abs(v.anchor[0]), 1e-5);
        try testing.expectApproxEqAbs(@as(f32, 1), @abs(v.anchor[1]), 1e-5);
    }
}

test "a box on the screen is the four sides of its rectangle, whatever its rotation" {
    var b = fresh();
    defer b.deinit(allocator);
    try b.box(allocator, .{ 10, 20, 0 }, .{ 4, 2, 9 }, .{ 0, 0, 1, 0 }, on_screen);
    try testing.expectEqual(@as(usize, 8), b.lines.items.len);
    for (b.lines.items) |v| try testing.expectEqual(@as(f32, 0), v.anchor[2]);
}

test "a sphere is three circles of the segments given, every vertex at its radius" {
    var b = fresh();
    defer b.deinit(allocator);
    try b.sphere(allocator, .{ 1, 2, 3 }, 2, world);
    try testing.expectEqual(@as(usize, 3 * 8 * 2), b.lines.items.len);
    for (b.lines.items) |v| {
        const d = sub(v.anchor, .{ 1, 2, 3 });
        try testing.expectApproxEqAbs(@as(f32, 2), length(d), 1e-5);
    }
}

test "a sphere on the screen is one circle" {
    var b = fresh();
    defer b.deinit(allocator);
    try b.sphere(allocator, .{ 5, 5, 0 }, 3, on_screen);
    try testing.expectEqual(@as(usize, 8 * 2), b.lines.items.len);
}

test "a capsule keeps every vertex within its radius of its axis" {
    var b = fresh();
    defer b.deinit(allocator);
    try b.capsule(allocator, .{ 0, 0, 0 }, .{ 0, 4, 0 }, 1, world);
    try testing.expect(b.lines.items.len > 0);
    for (b.lines.items) |v| {
        const y = std.math.clamp(v.anchor[1], 0, 4);
        const off = length(sub(v.anchor, .{ 0, y, 0 }));
        try testing.expectApproxEqAbs(@as(f32, 1), off, 1e-4);
    }
}

test "a capsule with no length is a sphere" {
    var b = fresh();
    defer b.deinit(allocator);
    try b.capsule(allocator, .{ 1, 1, 1 }, .{ 1, 1, 1 }, 1, world);
    try testing.expectEqual(@as(usize, 3 * 8 * 2), b.lines.items.len);
}

test "an arrow is its shaft and four strokes in the world, two on the screen" {
    var b = fresh();
    defer b.deinit(allocator);
    try b.arrow(allocator, .{ 0, 0, 0 }, .{ 0, 0, 5 }, 1, world);
    try testing.expectEqual(@as(usize, 10), b.lines.items.len);
    var s = fresh();
    defer s.deinit(allocator);
    try s.arrow(allocator, .{ 0, 0, 0 }, .{ 5, 0, 0 }, 1, on_screen);
    try testing.expectEqual(@as(usize, 6), s.lines.items.len);
    try testing.expectEqual([3]f32{ 5, 0, 0 }, s.lines.items[1].anchor);
}

test "a text is rectangles anchored at its position, laid out in pixels by the height" {
    var b = fresh();
    defer b.deinit(allocator);
    try b.text(allocator, .{ 100, 50, 0 }, 16, "I\nI", on_screen);
    try testing.expect(b.triangles.items.len > 0);
    try testing.expectEqual(@as(usize, 0), b.triangles.items.len % 6);
    var lowest: f32 = 0;
    for (b.triangles.items) |v| {
        try testing.expectEqual([3]f32{ 100, 50, 0 }, v.anchor);
        try testing.expect(v.offset[0] >= 0 and v.offset[0] <= 16);
        lowest = @max(lowest, v.offset[1]);
    }
    try testing.expect(lowest > 16 and lowest <= 32);
}

test "a character the font lacks and a space draw nothing but take their cell" {
    var b = fresh();
    defer b.deinit(allocator);
    try b.text(allocator, .{ 0, 0, 0 }, 8, " \xC3 .", world);
    var rightmost: f32 = 0;
    for (b.triangles.items) |v| rightmost = @max(rightmost, v.offset[0]);
    try testing.expect(b.triangles.items.len > 0);
    try testing.expect(rightmost > 24);
}

test "a primitive that does not fit takes nothing" {
    var b = fresh();
    defer b.deinit(allocator);
    b.line_capacity = 23;
    try testing.expectError(error.OutOfMemory, b.box(allocator, .{ 0, 0, 0 }, .{ 1, 1, 1 }, identity, world));
    try testing.expectEqual(@as(usize, 0), b.lines.items.len);
    try testing.expectEqual(@as(usize, 0), b.line_life.items.len);
    b.line_capacity = 24;
    try b.box(allocator, .{ 0, 0, 0 }, .{ 1, 1, 1 }, identity, world);
    try testing.expectEqual(@as(usize, 24), b.lines.items.len);
    b.triangle_capacity = 5;
    try testing.expectError(error.OutOfMemory, b.text(allocator, .{ 0, 0, 0 }, 8, "I", world));
    try testing.expectEqual(@as(usize, 0), b.triangles.items.len);
}

test "a primitive lives for its duration in frames of the time given and is drawn once at zero" {
    var b = fresh();
    defer b.deinit(allocator);
    try b.line(allocator, .{ 0, 0, 0 }, .{ 1, 0, 0 }, world);
    var timed = world;
    timed.duration = 1;
    try b.line(allocator, .{ 0, 0, 0 }, .{ 0, 1, 0 }, timed);
    try testing.expectEqual(@as(usize, 4), b.lines.items.len);
    b.expire(0.5);
    try testing.expectEqual(@as(usize, 2), b.lines.items.len);
    try testing.expectEqual([3]f32{ 0, 1, 0 }, b.lines.items[1].anchor);
    b.expire(0.5);
    try testing.expectEqual(@as(usize, 2), b.lines.items.len);
    b.expire(0.5);
    try testing.expectEqual(@as(usize, 0), b.lines.items.len);
    try testing.expectEqual(@as(usize, 0), b.line_life.items.len);
}

test "a timed text expires its rectangles together" {
    var b = fresh();
    defer b.deinit(allocator);
    var timed = on_screen;
    timed.duration = 0.25;
    try b.text(allocator, .{ 0, 0, 0 }, 8, "HI", timed);
    const count = b.triangles.items.len;
    b.expire(0.25);
    try testing.expectEqual(count, b.triangles.items.len);
    b.expire(0.25);
    try testing.expectEqual(@as(usize, 0), b.triangles.items.len);
}
