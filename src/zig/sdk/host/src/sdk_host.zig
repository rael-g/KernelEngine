//! The host of a program built on the C SDK: opens a project beside the executable, giving a configuration and an
//! assembly to compose, then makes the instances and runs the runner.

const std = @import("std");

pub const std_options: std.Options = .{ .signal_stack_size = null, .logFn = @import("log").Destination("ke_sdk").logFn };

pub const _DllMainCRTStartup = @import("dll_entry")._DllMainCRTStartup;

const abi_assembly = @import("abi_assembly");
const abi_composition_source = @import("abi_composition_source");
const abi_assembly_default = @import("abi_assembly_default_factory");
const abi_assembly_toml = @import("abi_assembly_toml_factory");
const abi_configuration = @import("abi_configuration");
const abi_configuration_source = @import("abi_configuration_source");
const abi_configuration_factory = @import("abi_configuration_factory");
const abi_configuration_toml = @import("abi_configuration_toml_factory");
const abi_file_system = @import("abi_file_system");
const abi_file_system_std = @import("abi_file_system_std_factory");
const abi_result = @import("abi_result");
const abi_runner = @import("abi_runner");
const abi_sdk = @import("abi_sdk_host_factory");
const heap = @import("heap");

const R = @import("result").Result(.{});
const log = std.log.scoped(.sdk);
const gpa = heap.gpa;

const Host = abi_sdk.c.ke_sdk_host;
const Code = abi_result.c.ke_result;

const path_capacity = std.Io.Dir.max_path_bytes;

/// What `ke_sdk_host_open` made, freed by `close` in the reverse order; a handle still zeroed was not made.
const State = struct {
    files: abi_file_system.c.ke_file_system_handle = .{},
    configuration: abi_configuration.c.ke_configuration_handle = .{},
    source: abi_configuration_source.c.ke_configuration_source_handle = .{},
    assembly: abi_assembly.c.ke_assembly_handle = .{},
    project_file: ?[:0]u8 = null,

    fn close(s: *State) void {
        if (s.assembly.destroy) |destroy| destroy(s.assembly.ref);
        if (s.source.destroy) |destroy| destroy(s.source.ref);
        if (s.configuration.destroy) |destroy| destroy(s.configuration.ref);
        if (s.files.destroy) |destroy| destroy(s.files.ref);
        if (s.project_file) |path| gpa.free(path);
        gpa.destroy(s);
    }
};

fn stateOf(host: ?*const Host) ?*State {
    const h = host orelse return null;
    return @ptrCast(@alignCast(h.handle orelse return null));
}

/// The path of `name` inside the directory of the running executable, owned by the caller.
fn besideExecutable(name: []const u8) R.Error![:0]u8 {
    var threaded: std.Io.Threaded = .init_single_threaded;
    var dir: [path_capacity]u8 = undefined;
    const length = std.process.executableDirPath(threaded.io(), &dir) catch |err| {
        log.warn("the directory of the executable is unknown: {t}", .{err});
        return error.NotFound;
    };
    return std.fmt.allocPrintSentinel(gpa, "{s}/{s}", .{ dir[0..length], name }, 0) catch error.OutOfMemory;
}

/// The function declared in paths.h.
export fn ke_sdk_beside_executable(name: ?[*:0]const u8, buffer: ?[*]u8, capacity: usize) callconv(.c) Code {
    const relative = name orelse return R.code(error.InvalidArgument);
    const out = buffer orelse return R.code(error.InvalidArgument);
    const path = besideExecutable(std.mem.span(relative)) catch |err| return R.code(err);
    defer gpa.free(path);
    if (path.len >= capacity) {
        log.warn("{s} does not fit in {d} bytes", .{ path, capacity });
        return R.code(error.InvalidArgument);
    }
    @memcpy(out[0 .. path.len + 1], path[0 .. path.len + 1]);
    return R.ok;
}

/// Runs one step of the opening, logging the step a failure names and keeping its code.
fn step(code: Code, comptime what: []const u8, project_dir: []const u8) Code {
    if (code != R.ok) log.warn("opening {s}: {s} failed with 0x{x:0>8}", .{ project_dir, what, code });
    return code;
}

fn open(s: *State, project_dir: [:0]const u8) R.Error!Code {
    const shaders = try besideExecutable("shaders");
    defer gpa.free(shaders);
    const font = std.fmt.allocPrintSentinel(gpa, "{s}/assets/fonts/LiberationSans-Regular.ttf", .{project_dir}, 0) catch return error.OutOfMemory;
    defer gpa.free(font);
    s.project_file = std.fmt.allocPrintSentinel(gpa, "{s}/Project", .{project_dir}, 0) catch return error.OutOfMemory;

    var made = step(abi_file_system_std.c.ke_file_system_std_create(project_dir.ptr, &s.files), "the file system", project_dir);
    if (made != R.ok) return made;
    made = step(abi_configuration_factory.c.ke_configuration_create(&s.configuration), "the configuration", project_dir);
    if (made != R.ok) return made;
    made = step(abi_configuration_toml.c.ke_configuration_toml_create(s.files.ref, &s.source), "the configuration source", project_dir);
    if (made != R.ok) return made;
    const configuration = s.configuration.ref.?;
    made = step(s.source.ref.?.load.?(s.source.ref, configuration, s.project_file.?.ptr), "the project file", project_dir);
    if (made != R.ok) return made;
    for ([_][3][*:0]const u8{
        .{ "binder", "shader_dir", shaders.ptr },
        .{ "service", "shader_dir", shaders.ptr },
        .{ "labels", "default_font", font.ptr },
    }) |value| {
        made = configuration.set_string.?(configuration, value[0], value[1], value[2]);
        if (made != R.ok) return made;
    }
    made = step(abi_assembly_default.c.ke_assembly_default_create(configuration, &s.assembly), "the assembly", project_dir);
    if (made != R.ok) return made;
    const assembly = s.assembly.ref.?;
    return assembly.add_external.?(assembly, "file_system", "ke_file_system", s.files.ref);
}

/// The function declared in host.h; what was made before a failure is destroyed.
export fn ke_sdk_host_open(project: ?[*:0]const u8, out_host: ?*Host) callconv(.c) Code {
    const out = out_host orelse return R.code(error.InvalidArgument);
    out.* = std.mem.zeroes(Host);
    const name = project orelse return R.code(error.InvalidArgument);
    const project_dir = besideExecutable(std.mem.span(name)) catch |err| return R.code(err);
    defer gpa.free(project_dir);
    const s = gpa.create(State) catch return R.code(error.OutOfMemory);
    s.* = .{};
    const made = open(s, project_dir) catch |err| R.code(err);
    if (made != R.ok) {
        s.close();
        return made;
    }
    out.* = .{ .handle = s, .configuration = s.configuration.ref, .assembly = s.assembly.ref };
    return R.ok;
}

/// The function declared in host.h; an absent project file composes nothing.
export fn ke_sdk_project_compose(host: ?*const Host) callconv(.c) Code {
    const s = stateOf(host) orelse return R.code(error.InvalidArgument);
    const files = s.files.ref.?;
    var stat: abi_file_system.c.ke_file_stat = undefined;
    if (files.stat.?(files, s.project_file.?.ptr, &stat) != R.ok) return R.ok;
    var source: abi_composition_source.c.ke_composition_source_handle = .{};
    const made = abi_assembly_toml.c.ke_assembly_toml_create(files, &source);
    if (made != R.ok) return made;
    defer source.destroy.?(source.ref);
    return source.ref.?.load.?(source.ref, s.assembly.ref, s.project_file.?.ptr);
}

fn start(assembly: *abi_assembly.c.ke_assembly) Code {
    const resolved = assembly.resolve.?(assembly, null, null);
    if (resolved != R.ok) return resolved;
    while (true) {
        const made = assembly.advance.?(assembly);
        if (made != abi_result.c.KE_RESULT_PENDING) return made;
    }
}

/// The function declared in host.h.
export fn ke_sdk_host_start(host: ?*const Host) callconv(.c) Code {
    const s = stateOf(host) orelse return R.code(error.InvalidArgument);
    return start(s.assembly.ref.?);
}

fn run(assembly: *abi_assembly.c.ke_assembly) Code {
    var instance: ?*anyopaque = null;
    const found = assembly.get.?(assembly, "runner", "ke_runner", &instance);
    if (found != R.ok) {
        log.warn("no instance named runner is made", .{});
        return found;
    }
    const runner: *abi_runner.c.ke_runner = @ptrCast(@alignCast(instance.?));
    return runner.run.?(runner);
}

/// The function declared in host.h.
export fn ke_sdk_host_run(host: ?*const Host) callconv(.c) Code {
    const s = stateOf(host) orelse return R.code(error.InvalidArgument);
    return run(s.assembly.ref.?);
}

/// The function declared in host.h.
export fn ke_sdk_host_close(host: ?*Host) callconv(.c) void {
    const s = stateOf(host) orelse return;
    s.close();
    host.?.* = std.mem.zeroes(Host);
}

const testing = std.testing;
const zsub = @import("zsub");

const AssemblySub = zsub.For(abi_assembly.c.ke_assembly);

var advances: u32 = 0;
var runner_given: ?*anyopaque = null;

fn pendingTwice(_: AssemblySub.Args(.advance)) Code {
    advances += 1;
    return if (advances <= 2) abi_result.c.KE_RESULT_PENDING else R.ok;
}

fn giveRunner(args: AssemblySub.Args(.get)) Code {
    args[3].?.* = runner_given;
    return R.ok;
}

test "starting resolves once and advances until nothing is pending" {
    var assembly: AssemblySub = undefined;
    try assembly.init();
    defer assembly.deinit();
    advances = 0;
    _ = assembly.when(.resolve).returns(R.ok);
    _ = assembly.when(.advance).does(pendingTwice);
    try R.check(start(assembly.api()));
    try assembly.received(.resolve).times(1);
    try assembly.received(.advance).times(3);
}

test "a composition that does not resolve creates nothing and keeps its code" {
    var assembly: AssemblySub = undefined;
    try assembly.init();
    defer assembly.deinit();
    _ = assembly.when(.resolve).returns(abi_assembly.c.KE_RESULT_ASSEMBLY_UNRESOLVED);
    try testing.expectEqual(@as(Code, abi_assembly.c.KE_RESULT_ASSEMBLY_UNRESOLVED), start(assembly.api()));
    try assembly.received(.advance).never();
}

test "running returns what the runner ended with, and its absence is the assembly's code" {
    var assembly: AssemblySub = undefined;
    try assembly.init();
    defer assembly.deinit();
    var runner: zsub.For(abi_runner.c.ke_runner) = undefined;
    try runner.init();
    defer runner.deinit();
    _ = runner.when(.run).returns(R.code(error.Io));
    runner_given = runner.api();
    _ = assembly.when(.get).does(giveRunner);
    try testing.expectEqual(R.code(error.Io), run(assembly.api()));

    var without: AssemblySub = undefined;
    try without.init();
    defer without.deinit();
    _ = without.when(.get).returns(R.code(error.NotFound));
    try testing.expectEqual(R.code(error.NotFound), run(without.api()));
}

test "a null or closed host is refused and closing it does nothing" {
    var closed = std.mem.zeroes(Host);
    try testing.expectEqual(R.code(error.InvalidArgument), ke_sdk_host_open(null, &closed));
    try testing.expectEqual(R.code(error.InvalidArgument), ke_sdk_host_open("project", null));
    for ([_]?*const Host{ null, &closed }) |host| {
        try testing.expectEqual(R.code(error.InvalidArgument), ke_sdk_project_compose(host));
        try testing.expectEqual(R.code(error.InvalidArgument), ke_sdk_host_start(host));
        try testing.expectEqual(R.code(error.InvalidArgument), ke_sdk_host_run(host));
    }
    ke_sdk_host_close(null);
    ke_sdk_host_close(&closed);
}

test "a path beside the executable ends with the name, and one that does not fit is refused" {
    var buffer: [path_capacity]u8 = undefined;
    try R.check(ke_sdk_beside_executable("project", &buffer, buffer.len));
    const path = std.mem.sliceTo(&buffer, 0);
    try testing.expect(std.mem.endsWith(u8, path, "/project"));
    try testing.expectEqual(R.code(error.InvalidArgument), ke_sdk_beside_executable("project", &buffer, path.len));
    try testing.expectEqual(R.code(error.InvalidArgument), ke_sdk_beside_executable(null, &buffer, buffer.len));
}

test "the host leaves no block allocated" {
    try heap.expectNoLeaks();
}
