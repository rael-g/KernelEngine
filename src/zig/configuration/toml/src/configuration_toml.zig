//! A configuration source that loads a TOML file into a configuration through the setter slots of
//! its contract.

const std = @import("std");

pub const std_options: std.Options = .{ .signal_stack_size = null, .logFn = @import("log").Destination("ke_configuration_toml").logFn };

const toml = @import("c");
const abi_configuration = @import("abi_configuration");
const abi_configuration_source = @import("abi_configuration_source");
const abi_file_system = @import("abi_file_system");
const abi_toml = @import("abi_configuration_toml_factory");
const abi_result = @import("abi_result");

const heap = @import("heap");
const gpa = heap.gpa;

const R = @import("result").Result(.{});
const log = std.log.scoped(.configuration_toml);

/// A value that matches none of the four readings is skipped without an error.
fn setScalar(cfg: [*c]abi_configuration.c.ke_configuration, section: [:0]const u8, key: [*c]const u8, tab: ?*toml.toml_table_t) R.Error!void {
    const di = toml.toml_int_in(tab, key);
    if (di.ok != 0) return R.check(cfg.*.set_int.?(cfg, section.ptr, key, di.u.i));

    const dd = toml.toml_double_in(tab, key);
    if (dd.ok != 0) return R.check(cfg.*.set_double.?(cfg, section.ptr, key, dd.u.d));

    const db = toml.toml_bool_in(tab, key);
    if (db.ok != 0) return R.check(cfg.*.set_bool.?(cfg, section.ptr, key, db.u.b != 0));

    const ds = toml.toml_string_in(tab, key);
    if (ds.ok != 0) {
        defer std.c.free(ds.u.s);
        return R.check(cfg.*.set_string.?(cfg, section.ptr, key, ds.u.s));
    }
}

/// Recursive; `load` makes the first call. A failed write or a failed section allocation returns
/// its error at once, and writes already made are not undone. The section path of a sub-table is
/// freed when its recursive call returns.
fn walkTable(cfg: [*c]abi_configuration.c.ke_configuration, tab: ?*toml.toml_table_t, section: [:0]const u8) R.Error!void {
    const n = toml.toml_table_nkval(tab) + toml.toml_table_narr(tab) + toml.toml_table_ntab(tab);
    var i: c_int = 0;
    while (i < n) : (i += 1) {
        const key = toml.toml_key_in(tab, i);
        if (key == null) continue;

        if (toml.toml_table_in(tab, key)) |sub| {
            const child = if (section.len == 0)
                try gpa.dupeZ(u8, std.mem.span(key))
            else
                try std.fmt.allocPrintSentinel(gpa, "{s}.{s}", .{ section, std.mem.span(key) }, 0);
            defer gpa.free(child);
            try walkTable(cfg, sub, child);
        } else if (toml.toml_array_in(tab, key)) |arr| {
            try walkArrayOfTables(cfg, arr, section, key);
        } else {
            try setScalar(cfg, section, key, tab);
        }
    }
}

/// An array of tables becomes one section per element, named by the array's key and the
/// element's index; an array of values becomes one key per element in the same section, named the
/// same way.
fn walkArrayOfTables(cfg: [*c]abi_configuration.c.ke_configuration, arr: *toml.toml_array_t, section: [:0]const u8, key: [*c]const u8) R.Error!void {
    const n = toml.toml_array_nelem(arr);
    if (n > 0 and toml.toml_table_at(arr, 0) == null) return walkArrayOfValues(cfg, arr, section, key);
    var j: c_int = 0;
    while (j < n) : (j += 1) {
        const sub = toml.toml_table_at(arr, j) orelse return;
        const child = if (section.len == 0)
            try std.fmt.allocPrintSentinel(gpa, "{s}.{d}", .{ std.mem.span(key), j }, 0)
        else
            try std.fmt.allocPrintSentinel(gpa, "{s}.{s}.{d}", .{ section, std.mem.span(key), j }, 0);
        defer gpa.free(child);
        try walkTable(cfg, sub, child);
    }
}

/// A value that matches none of the four readings is skipped without an error.
fn walkArrayOfValues(cfg: [*c]abi_configuration.c.ke_configuration, arr: *toml.toml_array_t, section: [:0]const u8, key: [*c]const u8) R.Error!void {
    const n = toml.toml_array_nelem(arr);
    var j: c_int = 0;
    while (j < n) : (j += 1) {
        const element = try std.fmt.allocPrintSentinel(gpa, "{s}.{d}", .{ std.mem.span(key), j }, 0);
        defer gpa.free(element);
        const di = toml.toml_int_at(arr, j);
        if (di.ok != 0) {
            try R.check(cfg.*.set_int.?(cfg, section.ptr, element.ptr, di.u.i));
            continue;
        }
        const dd = toml.toml_double_at(arr, j);
        if (dd.ok != 0) {
            try R.check(cfg.*.set_double.?(cfg, section.ptr, element.ptr, dd.u.d));
            continue;
        }
        const db = toml.toml_bool_at(arr, j);
        if (db.ok != 0) {
            try R.check(cfg.*.set_bool.?(cfg, section.ptr, element.ptr, db.u.b != 0));
            continue;
        }
        const ds = toml.toml_string_at(arr, j);
        if (ds.ok != 0) {
            defer std.c.free(ds.u.s);
            try R.check(cfg.*.set_string.?(cfg, section.ptr, element.ptr, ds.u.s));
        }
    }
}

/// The state behind the source the factory returns: the vtable and the borrowed file system every
/// load reads through; a load keeps nothing between calls.
const State = struct {
    api: abi_configuration_source.c.ke_configuration_source,
    fs: *abi_file_system.c.ke_file_system,
};

/// The whole file at `path` with a terminating zero, owned by the caller; null when there is no
/// such file, which is asked first so that its absence is not a failed read.
fn readText(fs: *abi_file_system.c.ke_file_system, path: [*c]const u8) R.Error!?[:0]u8 {
    var stat: abi_file_system.c.ke_file_stat = undefined;
    R.check(fs.stat.?(fs, path, &stat)) catch |err| switch (err) {
        error.NotFound => return null,
        else => return err,
    };
    if (stat.kind != abi_file_system.c.KE_FILE_KIND_FILE) return null;
    var opened: abi_file_system.c.ke_file_handle = undefined;
    try R.check(fs.open.?(fs, path, &opened));
    defer opened.destroy.?(opened.ref);
    const file = opened.ref.?;
    var size: u64 = 0;
    try R.check(file.size.?(file, &size));
    const text = try gpa.allocSentinel(u8, @intCast(size), 0);
    errdefer gpa.free(text);
    var done: usize = 0;
    while (done < text.len) {
        var read: usize = 0;
        R.check(file.read_at.?(file, done, text.ptr + done, text.len - done, &read)) catch |err| {
            log.warn("reading {s} failed: {t}", .{ path, err });
            return err;
        };
        if (read == 0) break;
        done += read;
    }
    return text[0..done :0];
}

/// Slot `load`. A file that does not exist succeeds with nothing written. A parse error fails
/// with general before any write, so the configuration is left unchanged, and the parser's message
/// is logged. The first failed write stops the walk and the writes before it stay. A null source,
/// configuration or path is an invalid argument.
fn load(self: [*c]abi_configuration_source.c.ke_configuration_source, cfg: [*c]abi_configuration.c.ke_configuration, path: [*c]const u8) callconv(.c) abi_result.c.ke_result {
    if (self == null or cfg == null or path == null) return R.code(error.InvalidArgument);
    const text = (readText(stateOf(self).fs, path) catch |err| return R.code(err)) orelse return R.ok;
    defer gpa.free(text);

    var errbuf: [256]u8 = std.mem.zeroes([256]u8);
    const root = toml.toml_parse(text.ptr, &errbuf, errbuf.len);
    if (root == null) {
        log.warn("{s} does not parse: {s}", .{ path, std.mem.sliceTo(&errbuf, 0) });
        return R.code(error.General);
    }
    defer toml.toml_free(root);

    walkTable(cfg, root, "") catch |err| {
        log.warn("loading {s} failed: {t}", .{ path, err });
        return R.code(err);
    };
    return R.ok;
}

fn stateOf(self: [*c]abi_configuration_source.c.ke_configuration_source) *State {
    return @fieldParentPtr("api", @as(*abi_configuration_source.c.ke_configuration_source, @ptrCast(self)));
}

fn destroy(self: [*c]abi_configuration_source.c.ke_configuration_source) callconv(.c) void {
    if (self == null) return;
    gpa.destroy(stateOf(self));
}

/// The factory. Fails with out of memory, leaving the handle zeroed, when the state cannot be
/// allocated.
export fn ke_configuration_toml_create(fs_in: ?*abi_file_system.c.ke_file_system, out_source: ?*abi_configuration_source.c.ke_configuration_source_handle) callconv(.c) abi_result.c.ke_result {
    const out = out_source orelse return R.code(error.InvalidArgument);
    out.* = std.mem.zeroes(abi_configuration_source.c.ke_configuration_source_handle);
    const fs = fs_in orelse return R.code(error.InvalidArgument);
    const s = gpa.create(State) catch {
        log.warn("creating the TOML source failed: out of memory", .{});
        return R.code(error.OutOfMemory);
    };
    s.* = .{ .api = std.mem.zeroes(abi_configuration_source.c.ke_configuration_source), .fs = fs };
    s.api.handle = s;
    s.api.load = load;
    out.* = .{ .ref = &s.api, .destroy = destroy };
    return R.ok;
}

const RecVal = union(enum) { int: i64, double: f64, boolean: bool, string: [:0]u8 };

/// A write captured by a mock setter. `section`, `key` and a string `value` are owned copies,
/// freed by `clearRecs`.
const Rec = struct {
    section: [:0]u8,
    key: [:0]u8,
    value: RecVal,
};

/// Writes captured by the mock setters until `clearRecs` empties it.
var g_recs: std.ArrayListUnmanaged(Rec) = .empty;

fn recPush(section: [*c]const u8, key: [*c]const u8, value: RecVal) void {
    g_recs.append(gpa, .{
        .section = gpa.dupeZ(u8, std.mem.span(section)) catch unreachable,
        .key = gpa.dupeZ(u8, std.mem.span(key)) catch unreachable,
        .value = value,
    }) catch unreachable;
}

fn mockSetInt(_: [*c]abi_configuration.c.ke_configuration, s: [*c]const u8, k: [*c]const u8, v: i64) callconv(.c) abi_result.c.ke_result {
    recPush(s, k, RecVal{ .int = v });
    return R.ok;
}
fn mockSetDouble(_: [*c]abi_configuration.c.ke_configuration, s: [*c]const u8, k: [*c]const u8, v: f64) callconv(.c) abi_result.c.ke_result {
    recPush(s, k, RecVal{ .double = v });
    return R.ok;
}
fn mockSetBool(_: [*c]abi_configuration.c.ke_configuration, s: [*c]const u8, k: [*c]const u8, v: bool) callconv(.c) abi_result.c.ke_result {
    recPush(s, k, RecVal{ .boolean = v });
    return R.ok;
}
fn mockSetString(_: [*c]abi_configuration.c.ke_configuration, s: [*c]const u8, k: [*c]const u8, v: [*c]const u8) callconv(.c) abi_result.c.ke_result {
    recPush(s, k, RecVal{ .string = gpa.dupeZ(u8, std.mem.span(v)) catch unreachable });
    return R.ok;
}

const zsub = @import("zsub");

var served: ?[]const u8 = null;
var served_file: abi_file_system.c.ke_file = .{ .handle = null, .size = sizeServed, .read_at = readServed };

fn statServed(args: zsub.For(abi_file_system.c.ke_file_system).Args(.stat)) abi_result.c.ke_result {
    const text = served orelse return R.code(error.NotFound);
    args[2].?.* = .{ .kind = abi_file_system.c.KE_FILE_KIND_FILE, .size = text.len };
    return R.ok;
}

fn openServed(args: zsub.For(abi_file_system.c.ke_file_system).Args(.open)) abi_result.c.ke_result {
    args[2].?.* = .{ .ref = &served_file, .destroy = closeServed };
    return R.ok;
}

fn sizeServed(_: ?*abi_file_system.c.ke_file, out_size: ?*u64) callconv(.c) abi_result.c.ke_result {
    out_size.?.* = served.?.len;
    return R.ok;
}

fn readServed(_: ?*abi_file_system.c.ke_file, offset: u64, dst: ?*anyopaque, len: usize, out_read: ?*usize) callconv(.c) abi_result.c.ke_result {
    const text = served.?;
    const from: usize = @intCast(offset);
    const n = @min(len, text.len - from);
    @memcpy(@as([*]u8, @ptrCast(dst.?))[0..n], text[from..][0..n]);
    out_read.?.* = n;
    return R.ok;
}

fn closeServed(_: ?*abi_file_system.c.ke_file) callconv(.c) void {}

/// A substitute file system serving `text` for every path, or no file at all when `text` is null.
fn servingFs(sub: *zsub.For(abi_file_system.c.ke_file_system), text: ?[]const u8) !*abi_file_system.c.ke_file_system {
    served = text;
    try sub.init();
    _ = sub.when(.stat).does(statServed);
    _ = sub.when(.open).does(openServed);
    return sub.api();
}

fn madeSource(fs: *abi_file_system.c.ke_file_system) !abi_configuration_source.c.ke_configuration_source_handle {
    var h: abi_configuration_source.c.ke_configuration_source_handle = undefined;
    try R.check(ke_configuration_toml_create(fs, &h));
    return h;
}

fn testLoad(cfg: *abi_configuration.c.ke_configuration, text: ?[]const u8) !bool {
    var sub: zsub.For(abi_file_system.c.ke_file_system) = undefined;
    const fs = try servingFs(&sub, text);
    defer sub.deinit();
    const h = try madeSource(fs);
    defer h.destroy.?(h.ref);
    const loaded = h.ref.?.load.?(h.ref, cfg, "Project") == R.ok;
    if (text == null) try sub.received(.open).never();
    return loaded;
}

fn mockConfig() abi_configuration.c.ke_configuration {
    var c: abi_configuration.c.ke_configuration = std.mem.zeroes(abi_configuration.c.ke_configuration);
    c.set_int = mockSetInt;
    c.set_double = mockSetDouble;
    c.set_bool = mockSetBool;
    c.set_string = mockSetString;
    return c;
}

fn clearRecs() void {
    for (g_recs.items) |*r| {
        gpa.free(r.section);
        gpa.free(r.key);
        switch (r.value) {
            .string => |sv| gpa.free(sv),
            else => {},
        }
    }
    g_recs.clearAndFree(gpa);
}

fn findInt(section: []const u8, key: []const u8) ?i64 {
    for (g_recs.items) |r| {
        if (std.mem.eql(u8, r.section, section) and std.mem.eql(u8, r.key, key)) {
            switch (r.value) {
                .int => |v| return v,
                else => {},
            }
        }
    }
    return null;
}

test "loads typed scalars per section" {
    defer clearRecs();
    const text =
        \\[shadow]
        \\resolution = 2048
        \\frustum_size = 30.5
        \\soft = false
        \\[render]
        \\shader_path = "res/shaders"
        \\
    ;

    var cfg = mockConfig();
    try std.testing.expect(try testLoad(&cfg, text));

    try std.testing.expectEqual(@as(?i64, 2048), findInt("shadow", "resolution"));

    var seen_double = false;
    var seen_bool = false;
    var seen_string = false;
    for (g_recs.items) |r| {
        if (std.mem.eql(u8, r.section, "shadow") and std.mem.eql(u8, r.key, "frustum_size")) {
            try std.testing.expectEqual(@as(f64, 30.5), r.value.double);
            seen_double = true;
        }
        if (std.mem.eql(u8, r.section, "shadow") and std.mem.eql(u8, r.key, "soft")) {
            try std.testing.expectEqual(false, r.value.boolean);
            seen_bool = true;
        }
        if (std.mem.eql(u8, r.section, "render") and std.mem.eql(u8, r.key, "shader_path")) {
            try std.testing.expectEqualStrings("res/shaders", r.value.string);
            seen_string = true;
        }
    }
    try std.testing.expect(seen_double and seen_bool and seen_string);
}

test "dotted sub-tables flatten to dotted section names" {
    defer clearRecs();
    const text =
        \\[shadow.cascade]
        \\count = 4
        \\
    ;

    var cfg = mockConfig();
    try std.testing.expect(try testLoad(&cfg, text));
    try std.testing.expectEqual(@as(?i64, 4), findInt("shadow.cascade", "count"));
}

test "an array of tables flattens to one section per element, named by its index" {
    defer clearRecs();
    const text =
        \\[input.map.Game.action.Jump]
        \\bindings = [{ key = 1 }, { key = 2 }]
        \\
    ;

    var cfg = mockConfig();
    try std.testing.expect(try testLoad(&cfg, text));
    try std.testing.expectEqual(@as(?i64, 1), findInt("input.map.Game.action.Jump.bindings.0", "key"));
    try std.testing.expectEqual(@as(?i64, 2), findInt("input.map.Game.action.Jump.bindings.1", "key"));
    try std.testing.expectEqual(@as(usize, 2), g_recs.items.len);
}

test "an array of values flattens to one key per element, named by its index" {
    defer clearRecs();
    const text =
        \\[render]
        \\scale = [1, 2]
        \\
    ;

    var cfg = mockConfig();
    try std.testing.expect(try testLoad(&cfg, text));
    try std.testing.expectEqual(@as(?i64, 1), findInt("render", "scale.0"));
    try std.testing.expectEqual(@as(?i64, 2), findInt("render", "scale.1"));
    try std.testing.expectEqual(@as(usize, 2), g_recs.items.len);
}

test "a missing file is not an error, is never read and writes nothing" {
    defer clearRecs();
    var cfg = mockConfig();
    try std.testing.expect(try testLoad(&cfg, null));
    try std.testing.expectEqual(@as(usize, 0), g_recs.items.len);
}

test "parse error returns false" {
    defer clearRecs();
    const text = "this is = = not valid toml\n";

    var cfg = mockConfig();
    try std.testing.expect(!try testLoad(&cfg, text));
}

test "null args rejected" {
    defer clearRecs();
    var cfg = mockConfig();
    var sub: zsub.For(abi_file_system.c.ke_file_system) = undefined;
    const fs = try servingFs(&sub, null);
    defer sub.deinit();
    var none: abi_configuration_source.c.ke_configuration_source_handle = undefined;
    try std.testing.expectError(error.InvalidArgument, R.check(ke_configuration_toml_create(null, &none)));
    const h = try madeSource(fs);
    defer h.destroy.?(h.ref);
    try std.testing.expectError(error.InvalidArgument, R.check(h.ref.?.load.?(null, &cfg, "x")));
    try std.testing.expectError(error.InvalidArgument, R.check(h.ref.?.load.?(h.ref, null, "x")));
    try std.testing.expectError(error.InvalidArgument, R.check(h.ref.?.load.?(h.ref, &cfg, null)));
}

test "loading a file and clearing the recorded values leaves no block allocated" {
    const text =
        \\[shadow]
        \\resolution = 2048
        \\[render]
        \\shader_path = "res/shaders"
        \\
    ;

    var cfg = mockConfig();
    try std.testing.expect(try testLoad(&cfg, text));
    clearRecs();
    try heap.expectNoLeaks();
}
