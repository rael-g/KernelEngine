const std = @import("std");

const docir = @import("docir");

const abi_stamp = @import("scripts/abi_stamp.zig");
const ToolTree = @import("scripts/tool_tree.zig").ToolTree;

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const root = b.build_root.path orelse @panic("build.zig must run from the repo root");

    const host_windows = b.graph.host.result.os.tag == .windows;
    const triplet = b.option([]const u8, "vcpkg-triplet", "vcpkg triplet of the target; default: the one vcpkg-triplets/ holds for the platform, else vcpkg's own") orelse
        defaultTriplet(b, root, target.result);
    const host_triplet = b.option([]const u8, "vcpkg-host-triplet", "vcpkg triplet of the host, chosen as -Dvcpkg-triplet is") orelse
        defaultTriplet(b, root, b.graph.host.result);

    const tools_dir = b.pathJoin(&.{ root, "build", "tools" });
    const zig_cache_dir = b.pathJoin(&.{ root, "build", "zig-cache" });

    const vcpkg_tool_version = "2026-07-13";
    const vcpkg_dir_default = b.pathJoin(&.{ tools_dir, b.fmt("vcpkg-{s}", .{vcpkg_tool_version}) });
    const vcpkg_root = b.option([]const u8, "vcpkg-root", "path to the vcpkg checkout") orelse
        b.graph.environ_map.get("VCPKG_ROOT") orelse
        vcpkg_dir_default;
    const vcpkg_exe = b.pathJoin(&.{ vcpkg_root, if (host_windows) "vcpkg.exe" else "vcpkg" });
    const vcpkg_archives = b.pathJoin(&.{ root, "build", "vcpkg-archives" });
    const vcpkg_registries = b.pathJoin(&.{ root, "build", "vcpkg-registries" });
    const zig_global_cache_dir = b.pathJoin(&.{ root, "build", "zig-global" });
    createDirs(b, &.{ vcpkg_archives, vcpkg_registries });

    const slang_version = "2026.19";
    const slangc_given = b.option([]const u8, "slangc", "a slangc of your own, for a host the build carries no slang package for");
    const wgpu_given = b.option([]const u8, "wgpu-native", "a wgpu-native directory of your own, holding include/ and lib/, for a target the build carries no package for");
    const slang_package_name = slang_package_name: {
        if (slangc_given != null) break :slang_package_name null;
        break :slang_package_name packageFor(b.graph.host.result, "slang_linux", "slang_windows") orelse
            std.process.fatal("no slang package for the host {s}; pass -Dslangc=<path to slangc>", .{hostName(b, b.graph.host.result)});
    };
    const wgpu_package_name = wgpu_package_name: {
        if (wgpu_given != null) break :wgpu_package_name null;
        break :wgpu_package_name packageFor(target.result, "wgpu_linux", "wgpu_windows") orelse
            std.process.fatal("no wgpu-native package for the target {s}; pass -Dwgpu-native=<directory with include/ and lib/>", .{hostName(b, target.result)});
    };
    const slang_package = if (slang_package_name) |name| b.lazyDependency(name, .{}) else null;
    const wgpu_package = if (wgpu_package_name) |name| b.lazyDependency(name, .{}) else null;
    const renderdoc_package = b.lazyDependency(if (host_windows) "renderdoc_windows" else "renderdoc_linux", .{});
    const fetches_vcpkg = std.mem.eql(u8, vcpkg_root, vcpkg_dir_default);
    if (fetches_vcpkg and packageFor(b.graph.host.result, "vcpkg", "vcpkg") == null)
        std.process.fatal("no vcpkg binary is fetched for the host {s}; pass -Dvcpkg-root=<vcpkg checkout> or set VCPKG_ROOT", .{hostName(b, b.graph.host.result)});
    const vcpkg_package = if (fetches_vcpkg) b.lazyDependency("vcpkg_bundle", .{}) else null;
    if ((slang_package_name != null and slang_package == null) or (wgpu_package_name != null and wgpu_package == null) or
        renderdoc_package == null or (fetches_vcpkg and vcpkg_package == null)) return;

    const vcpkg_name = if (host_windows) "vcpkg.exe" else "vcpkg";
    const vcpkg_asset = if (host_windows) "vcpkg.exe" else "vcpkg-glibc";
    const vcpkg_sha256 = if (host_windows) "67958c6a13a35130ff8035bef33097ffe3376a6708577a826cfa41fa592db611" else "9f68d6f2158c8a1ae4800260fad2972a21a48f2d43c02d40e79049650b5260c9";
    const vcpkg_ready: *std.Build.Step = if (vcpkg_package) |package| &ToolTree.create(b, "lay out vcpkg", .{
        .package = package.path(""),
        .dest = vcpkg_root,
        .stamp = vcpkg_tool_version,
        .added = &.{.{ .path = vcpkg_name, .source = fetchFile(b, b.fmt("https://github.com/microsoft/vcpkg-tool/releases/download/{s}/{s}", .{ vcpkg_tool_version, vcpkg_asset }), vcpkg_sha256, vcpkg_name) }},
    }).step else b.step("vcpkg-given", "the vcpkg checkout given by -Dvcpkg-root or VCPKG_ROOT");

    const vcpkg_installed = if (std.mem.eql(u8, triplet, host_triplet))
        b.pathJoin(&.{ root, "build", "vcpkg-installed" })
    else
        b.pathJoin(&.{ root, "build", b.fmt("vcpkg-installed-{s}", .{triplet}) });
    const vcpkg_overlay_triplets = b.pathJoin(&.{ root, "vcpkg-triplets" });
    var vcpkg_install_args: std.ArrayList([]const u8) = .empty;
    vcpkg_install_args.appendSlice(b.allocator, &.{
        vcpkg_exe,
        "install",
        b.fmt("--triplet={s}", .{triplet}),
        b.fmt("--x-manifest-root={s}", .{root}),
        b.fmt("--x-install-root={s}", .{vcpkg_installed}),
        b.fmt("--overlay-triplets={s}", .{vcpkg_overlay_triplets}),
        b.fmt("--host-triplet={s}", .{host_triplet}),
    }) catch @panic("OOM");
    const vcpkg_install = b.addSystemCommand(vcpkg_install_args.items);
    vcpkg_install.setEnvironmentVariable("ZIG_LOCAL_CACHE_DIR", zig_cache_dir);
    vcpkg_install.setEnvironmentVariable("ZIG_GLOBAL_CACHE_DIR", zig_global_cache_dir);
    vcpkg_install.setEnvironmentVariable("VCPKG_DEFAULT_BINARY_CACHE", vcpkg_archives);
    vcpkg_install.setEnvironmentVariable("X_VCPKG_REGISTRIES_CACHE", vcpkg_registries);
    vcpkg_install.step.dependOn(vcpkg_ready);

    const ports_digest = portsDigest(b, root, &.{ vcpkg_tool_version, @import("builtin").zig_version_string, triplet, host_triplet });
    const ports_stamp = b.pathJoin(&.{ vcpkg_installed, "ke-ports.stamp" });
    const ports_step: *std.Build.Step = if (portsCurrent(b, ports_stamp, ports_digest, b.pathJoin(&.{ vcpkg_installed, triplet, "lib" })))
        b.step("vcpkg-current", "the installed ports match the manifest, the triplets and the toolchain")
    else blk: {
        const write_stamp = b.addUpdateSourceFiles();
        write_stamp.addBytesToSource(b.dupe(&ports_digest), ports_stamp[root.len + 1 ..]);
        write_stamp.step.dependOn(&vcpkg_install.step);
        break :blk &write_stamp.step;
    };

    const vcpkg_include = b.pathJoin(&.{ vcpkg_installed, triplet, "include" });
    const vcpkg_lib = b.pathJoin(&.{ vcpkg_installed, triplet, "lib" });
    const flecs_lib = if (optimize == .Debug) b.pathJoin(&.{ vcpkg_installed, triplet, "debug", "lib" }) else vcpkg_lib;

    const src_c = b.pathJoin(&.{ root, "src/c" });
    const src_zig = b.pathJoin(&.{ root, "src/zig" });
    const tomlc99_dir = b.dependency("tomlc99", .{}).path("").getPath(b);
    const absolute_prefix = if (std.fs.path.isAbsolute(b.install_prefix))
        b.install_prefix
    else
        b.pathJoin(&.{ root, b.install_prefix });

    const slang_dir = b.pathJoin(&.{ tools_dir, b.fmt("slang-{s}", .{slang_version}) });
    const slangc: std.Build.LazyPath = if (slang_package) |package| ToolTree.create(b, "lay out slang", .{
        .package = package.path(""),
        .dest = slang_dir,
        .stamp = slang_version,
        .executable_dirs = &.{"bin"},
    }).path(if (host_windows) "bin/slangc.exe" else "bin/slangc") else .{ .cwd_relative = slangc_given.? };

    const kcov: ?std.Build.LazyPath = if (b.option(bool, "coverage", "Build kcov and give the coverage step every plugin's test coverage") orelse false)
        if (b.lazyDependency("kcov", .{
            .target = b.resolveTargetQuery(.{ .cpu_arch = b.graph.host.result.cpu.arch, .os_tag = .linux, .abi = .musl }),
            .optimize = .ReleaseSafe,
        })) |package| package.artifact("kcov").getEmittedBin() else null
    else
        null;

    const libraries_step = b.allocator.create(std.Build.Step) catch @panic("OOM");
    libraries_step.* = std.Build.Step.init(.{ .id = .custom, .name = "plugin libraries", .owner = b });
    var ctx = Ctx{
        .b = b,
        .root = root,
        .prefix = absolute_prefix,
        .vcpkg_step = ports_step,
        .exe_suffix = if (target.result.os.tag == .windows) ".exe" else "",
        .slangc = slangc,
        .plugins_step = b.step("plugins", "Build every native plugin into the shared prefix"),
        .cdelta_tool = cdeltaTool(b, root),
        .libraries_step = libraries_step,
        .test_step = b.step("test", "Run every plugin's own Zig tests"),
        .docs_step = b.step("docs", "Write the documentation of the native sources"),
        .kcov = kcov,
    };

    const docir_exe = b.dependency("docir", .{ .target = b.graph.host, .optimize = .ReleaseSafe }).artifact("docir");
    const docir_install = b.addInstallArtifact(docir_exe, .{});
    b.getInstallStep().dependOn(&docir_install.step);
    ctx.docs_step.dependOn(&docir_install.step);
    ctx.docs_step.dependOn(docir.addSourceDocs(b, docir_exe, b.path("src"), .{
        .name = "engine",
        .title = "KernelEngine",
        .pages = true,
        .excluded_dirs = &.{ b.path("src/csharp"), b.path("src/shaders") },
        .excluded_names = &.{ "build.zig", "third_party" },
    }));

    ctx.moduleTests("ke_abi", .{ .target = target, .optimize = optimize }, .generated);
    ctx.moduleTests("ke_logger", .{ .target = target, .optimize = optimize }, .measured);
    ctx.moduleTests("ke_result", .{ .target = target, .optimize = optimize }, .measured);
    ctx.moduleTests("ke_io_pending_reads", .{ .target = target, .optimize = optimize }, .measured);
    ctx.moduleTests("ke_frame_readback", .{ .target = target, .optimize = optimize }, .measured);
    ctx.moduleTests("ke_input_names", .{ .target = target, .optimize = optimize }, .measured);
    ctx.moduleTests("ke_settings_schema", .{ .target = target, .optimize = optimize }, .measured);
    ctx.moduleTests("ke_part", .{ .target = target, .optimize = optimize }, .measured);
    ctx.moduleTests("ke_node_catalogue", .{ .target = target, .optimize = optimize }, .measured);

    _ = ctx.member("ke_ecs_flecs", .{
        .target = target,
        .optimize = optimize,
        .@"flecs-include" = vcpkg_include,
        .@"flecs-lib" = b.pathJoin(&.{ flecs_lib, "libflecs_static.a" }),
    }, &.{}, .has_tests);

    _ = ctx.member("ke_input_default", .{
        .target = target,
        .optimize = optimize,
    }, &.{}, .has_tests);

    const resource_cache_default = ctx.member("ke_resource_cache_default", .{
        .target = target,
        .optimize = optimize,
    }, &.{}, .has_tests);

    _ = ctx.member("ke_file_system_std", .{
        .target = target,
        .optimize = optimize,
    }, &.{}, .has_tests);

    _ = ctx.member("ke_io_std", .{
        .target = target,
        .optimize = optimize,
    }, &.{}, .has_tests);

    _ = ctx.member("ke_assembly_default", .{
        .target = target,
        .optimize = optimize,
    }, &.{}, .has_tests);

    _ = ctx.member("ke_runner_headless", .{
        .target = target,
        .optimize = optimize,
    }, &.{}, .has_tests);

    _ = ctx.member("ke_runner_window", .{
        .target = target,
        .optimize = optimize,
    }, &.{}, .has_tests);

    _ = ctx.member("ke_io_inline", .{
        .target = target,
        .optimize = optimize,
    }, &.{}, .has_tests);

    _ = ctx.member("ke_job_system_enki", .{
        .target = target,
        .optimize = optimize,
        .@"enki-include" = b.pathJoin(&.{ vcpkg_include, "enkiTS" }),
        .@"enki-lib" = vcpkg_lib,
    }, &.{}, .has_tests);

    _ = ctx.member("ke_job_system_inline", .{
        .target = target,
        .optimize = optimize,
    }, &.{}, .has_tests);

    _ = ctx.member("ke_async_enki", .{
        .target = target,
        .optimize = optimize,
        .@"enki-include" = b.pathJoin(&.{ vcpkg_include, "enkiTS" }),
        .@"enki-lib" = vcpkg_lib,
    }, &.{}, .has_tests);

    _ = ctx.member("ke_async_inline", .{
        .target = target,
        .optimize = optimize,
    }, &.{}, .has_tests);

    _ = ctx.member("ke_scheduler", .{
        .target = target,
        .optimize = optimize,
    }, &.{}, .has_tests);

    _ = ctx.member("ke_schedule", .{
        .target = target,
        .optimize = optimize,
    }, &.{}, .has_tests);

    _ = ctx.member("ke_framework", .{
        .target = target,
        .optimize = optimize,
        .@"tomlc99-dir" = tomlc99_dir,
    }, &.{}, .has_tests);

    _ = ctx.member("ke_window_glfw", .{
        .target = target,
        .optimize = optimize,
        .@"glfw-include" = vcpkg_include,
        .@"glfw-lib" = vcpkg_lib,
    }, &.{}, .has_tests);

    _ = ctx.member("ke_asset_stb_image", .{
        .target = target,
        .optimize = optimize,
        .@"stb-include" = vcpkg_include,
    }, &.{}, .has_tests);

    _ = ctx.member("ke_audio_miniaudio", .{
        .target = target,
        .optimize = optimize,
        .@"miniaudio-include" = vcpkg_include,
        .@"ke-resource-cache-lib-dir" = b.pathJoin(&.{ ctx.prefix, "lib" }),
    }, &.{&resource_cache_default.step}, .has_tests);

    _ = ctx.member("ke_text_stb_truetype", .{
        .target = target,
        .optimize = optimize,
        .@"stb-include" = vcpkg_include,
    }, &.{}, .has_tests);

    _ = ctx.member("ke_physics_2d_box2d", .{
        .target = target,
        .optimize = optimize,
        .@"box2d-include" = vcpkg_include,
        .@"box2d-lib" = b.pathJoin(&.{ vcpkg_lib, "libbox2d.a" }),
    }, &.{}, .has_tests);

    const is_windows = target.result.os.tag == .windows;
    const assimp_libs = b.fmt("{s}|{s}|{s}|{s}|{s}|{s}", .{
        b.pathJoin(&.{ vcpkg_lib, "libassimp.a" }),
        b.pathJoin(&.{ vcpkg_lib, "libpolyclipping.a" }),
        b.pathJoin(&.{ vcpkg_lib, "libpoly2tri.a" }),
        b.pathJoin(&.{ vcpkg_lib, "libpugixml.a" }),
        b.pathJoin(&.{ vcpkg_lib, if (is_windows) "libzs.a" else "libz.a" }),
        b.pathJoin(&.{ vcpkg_lib, if (is_windows) "libminizips.a" else "libminizip.a" }),
    });
    _ = ctx.member("ke_asset_assimp", .{
        .target = target,
        .optimize = optimize,
        .@"assimp-include" = vcpkg_include,
        .@"assimp-libs" = assimp_libs,
        .@"stb-include" = vcpkg_include,
    }, &.{}, .has_tests);

    _ = ctx.member("ke_configuration", .{
        .target = target,
        .optimize = optimize,
    }, &.{}, .has_tests);

    _ = ctx.member("ke_configuration_toml", .{
        .target = target,
        .optimize = optimize,
        .@"tomlc99-dir" = tomlc99_dir,
    }, &.{}, .has_tests);

    _ = ctx.member("ke_assembly_toml", .{
        .target = target,
        .optimize = optimize,
        .@"tomlc99-dir" = tomlc99_dir,
    }, &.{}, .has_tests);

    _ = ctx.member("ke_composition_templates", .{
        .target = target,
        .optimize = optimize,
    }, &.{}, .has_tests);

    const wgpu_native_filename = b.fmt("{s}wgpu_native{s}", .{ target.result.libPrefix(), target.result.dynamicLibSuffix() });
    const wgpu_root: std.Build.LazyPath = if (wgpu_package) |package| package.path("") else .{ .cwd_relative = wgpu_given.? };
    const wgpu_include = wgpu_root.path(b, "include").getPath(b);
    const wgpu_lib_dir = wgpu_root.path(b, "lib").getPath(b);
    const gpu_device_webgpu = ctx.member("ke_gpu_device_webgpu", .{
        .target = target,
        .optimize = optimize,
        .@"wgpu-include" = wgpu_include,
        .@"wgpu-lib" = wgpu_lib_dir,
    }, &.{}, .has_tests);

    const wgpu_copy = b.addInstallLibFile(wgpu_root.path(b, b.pathJoin(&.{ "lib", wgpu_native_filename })), wgpu_native_filename);
    wgpu_copy.step.dependOn(&gpu_device_webgpu.step);

    const lib_dir = b.pathJoin(&.{ ctx.prefix, "lib" });

    _ = ctx.member("ke_view_space", .{
        .target = target,
        .optimize = optimize,
    }, &.{}, .has_tests);

    _ = ctx.member("ke_render_camera", .{
        .target = target,
        .optimize = optimize,
    }, &.{}, .has_tests);

    const gpu_render_target_texture = ctx.member("ke_gpu_render_target_texture", .{
        .target = target,
        .optimize = optimize,
    }, &.{}, .has_tests);

    const renderdoc_version = "1.46";
    const renderdoc_dir = b.pathJoin(&.{ tools_dir, b.fmt("renderdoc-{s}", .{renderdoc_version}) });
    const renderdoc_include = b.pathJoin(&.{ renderdoc_dir, if (host_windows) "" else "include" });
    const renderdoc_layer = "implicit_layer.d/renderdoc_capture.json";
    const renderdoc_fetch = ToolTree.create(b, "lay out RenderDoc", .{
        .package = renderdoc_package.?.path(""),
        .dest = renderdoc_dir,
        .stamp = renderdoc_version,
        .executable_dirs = &.{"bin"},
        .patched = if (host_windows) &.{} else &.{.{
            .from = "etc/vulkan/" ++ renderdoc_layer,
            .to = "share/vulkan/" ++ renderdoc_layer,
            .find = "\"library_path\": \"/io/dist/lib/librenderdoc.so\"",
            .replace = "\"library_path\": \"../../../lib/librenderdoc.so\"",
        }},
    });

    _ = ctx.member("ke_gpu_render_target_renderdoc", .{
        .target = target,
        .optimize = optimize,
        .@"renderdoc-include" = renderdoc_include,
    }, &.{&renderdoc_fetch.step}, .has_tests);

    const shaders_out = b.pathJoin(&.{ ctx.prefix, "bin", "shaders" });
    const shader_lib_dir = b.pathJoin(&.{ root, "src/shaders" });
    const binder_shader_dir = b.pathJoin(&.{ src_zig, "render/binder_grouped/shaders" });

    const tonemap_vs = ctx.shader("tonemap", "vertex", "vs_main", b.pathJoin(&.{ src_zig, "render/tonemap/shaders/tonemap.slang" }), shaders_out, &.{shader_lib_dir}, null);
    const tonemap_fs = ctx.shader("tonemap", "fragment", "fs_main", b.pathJoin(&.{ src_zig, "render/tonemap/shaders/tonemap.slang" }), shaders_out, &.{shader_lib_dir}, null);
    _ = ctx.member("ke_render_tonemap", .{
        .target = target,
        .optimize = optimize,
    }, &.{ &tonemap_vs.step, &tonemap_fs.step }, .has_tests);

    _ = ctx.member("ke_physics_body2d", .{
        .target = target,
        .optimize = optimize,
    }, &.{}, .has_tests);

    _ = ctx.member("ke_extraction_default", .{
        .target = target,
        .optimize = optimize,
    }, &.{}, .has_tests);

    _ = ctx.member("ke_render_graph_simple", .{
        .target = target,
        .optimize = optimize,
    }, &.{}, .has_tests);

    _ = ctx.member("ke_audio_module", .{
        .target = target,
        .optimize = optimize,
    }, &.{}, .has_tests);

    const skybox_vs = ctx.shader("skybox", "vertex", "vs_main", b.pathJoin(&.{ src_zig, "render/skybox/shaders/skybox.slang" }), shaders_out, &.{shader_lib_dir}, null);
    const skybox_fs = ctx.shader("skybox", "fragment", "fs_main", b.pathJoin(&.{ src_zig, "render/skybox/shaders/skybox.slang" }), shaders_out, &.{shader_lib_dir}, null);
    _ = ctx.member("ke_render_skybox", .{
        .target = target,
        .optimize = optimize,
    }, &.{ &skybox_vs.step, &skybox_fs.step }, .has_tests);

    const ui_vs = ctx.shader("ui", "vertex", "vs_main", b.pathJoin(&.{ src_zig, "render/ui/shaders/ui.slang" }), shaders_out, &.{shader_lib_dir}, null);
    const ui_fs = ctx.shader("ui", "fragment", "fs_main", b.pathJoin(&.{ src_zig, "render/ui/shaders/ui.slang" }), shaders_out, &.{shader_lib_dir}, null);
    _ = ctx.member("ke_render_ui", .{
        .target = target,
        .optimize = optimize,
    }, &.{ &ui_vs.step, &ui_fs.step }, .has_tests);

    const shadow_vs = ctx.shader("shadow", "vertex", "vs_main", b.pathJoin(&.{ src_zig, "render/shadow/shaders/shadow.slang" }), shaders_out, &.{}, null);
    const shadow_fs = ctx.shader("shadow", "fragment", "fs_main", b.pathJoin(&.{ src_zig, "render/shadow/shaders/shadow.slang" }), shaders_out, &.{}, null);
    _ = ctx.member("ke_render_shadow", .{
        .target = target,
        .optimize = optimize,
    }, &.{ &shadow_vs.step, &shadow_fs.step }, .has_tests);

    const cluster_cs = ctx.shader("cluster_cull", "compute", "cs_main", b.pathJoin(&.{ src_zig, "render/cluster/shaders/cluster_cull.slang" }), shaders_out, &.{shader_lib_dir}, null);
    _ = ctx.member("ke_render_cluster", .{
        .target = target,
        .optimize = optimize,
    }, &.{&cluster_cs.step}, .has_tests);

    const dl_includes = [_][]const u8{ shader_lib_dir, b.pathJoin(&.{ src_zig, "render/deferred_lighting/shaders" }) };
    const deferred_lighting_vs = ctx.shader("deferred_lighting", "vertex", "vs_main", b.pathJoin(&.{ src_zig, "render/deferred_lighting/shaders/deferred_lighting.slang" }), shaders_out, &dl_includes, null);
    const deferred_lighting_fs = ctx.shader("deferred_lighting", "fragment", "fs_main", b.pathJoin(&.{ src_zig, "render/deferred_lighting/shaders/deferred_lighting.slang" }), shaders_out, &dl_includes, null);
    _ = ctx.member("ke_render_deferred_lighting", .{
        .target = target,
        .optimize = optimize,
    }, &.{ &deferred_lighting_vs.step, &deferred_lighting_fs.step }, .has_tests);

    var materials_dir_list: std.ArrayList([]const u8) = .empty;
    materials_dir_list.append(b.allocator, b.pathJoin(&.{ shader_lib_dir, "materials" })) catch @panic("OOM");
    if (b.option([]const u8, "material-dirs", "'|'-separated directories of authored materials to compile beside the engine's")) |extra| {
        var it = std.mem.splitScalar(u8, extra, '|');
        while (it.next()) |dir| {
            if (dir.len != 0) materials_dir_list.append(b.allocator, dir) catch @panic("OOM");
        }
    }
    const materials_dirs = materials_dir_list.items;

    const gbuffer_includes = [_][]const u8{ shader_lib_dir, binder_shader_dir, b.pathJoin(&.{ src_zig, "render/gbuffer/shaders" }) };
    const gbuffer_material_shaders = ctx.materialShaders(
        "gbuffer",
        b.pathJoin(&.{ src_zig, "render/gbuffer/shaders/gbuffer_material.slang.in" }),
        &gbuffer_includes,
        shaders_out,
        materials_dirs,
    );
    const gbuffer = ctx.member("ke_render_gbuffer", .{
        .target = target,
        .optimize = optimize,
    }, &.{}, .has_tests);
    for (gbuffer_material_shaders) |s| gbuffer.step.dependOn(&s.step);

    const forward_includes = [_][]const u8{ shader_lib_dir, binder_shader_dir, b.pathJoin(&.{ src_zig, "render/forward/shaders" }) };
    const forward_material_shaders = ctx.materialShaders(
        "forward",
        b.pathJoin(&.{ src_zig, "render/forward/shaders/forward_material.slang.in" }),
        &forward_includes,
        shaders_out,
        materials_dirs,
    );
    const forward = ctx.member("ke_render_forward", .{
        .target = target,
        .optimize = optimize,
    }, &.{}, .has_tests);
    for (forward_material_shaders) |s| forward.step.dependOn(&s.step);

    const binder_gen_dir = b.pathJoin(&.{ ctx.prefix, "gen", "render_binder_grouped" });
    const material_params = ctx.reflection("material_params", b.pathJoin(&.{ binder_shader_dir, "material_params.slang" }), binder_gen_dir, &.{shader_lib_dir});
    const material_params_json = b.pathJoin(&.{ binder_gen_dir, "material_params.json" });

    _ = ctx.member("ke_render_binder_grouped", .{
        .target = target,
        .optimize = optimize,
        .@"material-params-json" = material_params_json,
    }, &.{&material_params.step}, .has_tests);

    const blit_vs = ctx.shader("blit", "vertex", "vs_main", b.pathJoin(&.{ src_zig, "render/service/shaders/blit.slang" }), shaders_out, &.{shader_lib_dir}, null);
    const blit_fs = ctx.shader("blit", "fragment", "fs_main", b.pathJoin(&.{ src_zig, "render/service/shaders/blit.slang" }), shaders_out, &.{shader_lib_dir}, null);
    _ = ctx.member("ke_render_service", .{
        .@"ke-lib-dir" = lib_dir,
        .target = target,
        .optimize = optimize,
    }, &.{ &resource_cache_default.step, &blit_vs.step, &blit_fs.step }, .has_tests);

    _ = ctx.member("ke_render_frame", .{
        .target = target,
        .optimize = optimize,
    }, &.{}, .has_tests);

    _ = ctx.member("ke_render_scene", .{
        .target = target,
        .optimize = optimize,
    }, &.{}, .has_tests);

    ctx.plugins_step.dependOn(ctx.libraries_step);
    b.getInstallStep().dependOn(&wgpu_copy.step);
    b.getInstallStep().dependOn(ctx.plugins_step);
    ctx.plugins_step.dependOn(&wgpu_copy.step);

    var stamp_threaded: std.Io.Threaded = .init(b.allocator, .{});
    defer stamp_threaded.deinit();
    const stamp_text = abi_stamp.compute(b.allocator, stamp_threaded.io(), root) catch |err|
        std.debug.panic("cannot stamp the contract headers: {s}", .{@errorName(err)});
    const stamp_install = b.addInstallFileWithDir(b.addWriteFiles().add("abi.stamp", stamp_text), .prefix, "abi.stamp");
    stamp_install.step.dependOn(ctx.libraries_step);
    stamp_install.step.dependOn(&wgpu_copy.step);
    b.getInstallStep().dependOn(&stamp_install.step);
    ctx.plugins_step.dependOn(&stamp_install.step);

    if (target.result.os.tag == .windows) {
        const copy_dlls_to_bin = b.addInstallDirectory(.{
            .source_dir = .{ .cwd_relative = lib_dir },
            .install_dir = .bin,
            .install_subdir = "",
            .include_extensions = &.{".dll"},
        });
        copy_dlls_to_bin.step.dependOn(ctx.libraries_step);
        copy_dlls_to_bin.step.dependOn(&wgpu_copy.step);
        b.getInstallStep().dependOn(&copy_dlls_to_bin.step);
    }

    const demo15 = ctx.example("c_demo_15", .{
        .target = target,
        .optimize = optimize,
        .@"shader-name" = "triangle",
        .slangc = ctx.slangc,
        .@"include-dirs" = joinPaths(b, &.{
            b.pathJoin(&.{ src_c, "configuration" }),
            b.pathJoin(&.{ src_c, "window" }),
            b.pathJoin(&.{ src_c, "math" }),
            b.pathJoin(&.{ src_zig, "common/include" }),
            b.pathJoin(&.{ src_c, "result" }),
            b.pathJoin(&.{ src_zig, "render/texture_target/include" }),
            b.pathJoin(&.{ src_zig, "render/webgpu/include" }),
            b.pathJoin(&.{ src_c, "render" }),
            b.pathJoin(&.{ src_c, "render" }),
            b.pathJoin(&.{ src_c, "tasks" }),
            b.pathJoin(&.{ src_c, "configuration" }),
            vcpkg_include,
        }),
        .libs = joinPaths(b, &.{
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_gpu_render_target_texture") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_gpu_device_webgpu") }),
        }),
    }, &.{ &gpu_render_target_texture.step, &gpu_device_webgpu.step });

    const demo16 = ctx.example("c_demo_16", .{
        .target = target,
        .optimize = optimize,
        .@"include-dirs" = joinPaths(b, &.{
            b.pathJoin(&.{ src_c, "ecs" }),
            b.pathJoin(&.{ src_c, "tasks" }),
            b.pathJoin(&.{ src_c, "configuration" }),
            b.pathJoin(&.{ src_c, "configuration" }),
            b.pathJoin(&.{ src_c, "window" }),
            b.pathJoin(&.{ src_c, "ecs" }),
            b.pathJoin(&.{ src_c, "math" }),
            b.pathJoin(&.{ src_zig, "common/include" }),
            b.pathJoin(&.{ src_c, "result" }),
            b.pathJoin(&.{ src_c, "render" }),
            b.pathJoin(&.{ src_c, "render" }),
            b.pathJoin(&.{ src_c, "render" }),
            b.pathJoin(&.{ src_c, "render" }),
            b.pathJoin(&.{ src_c, "tasks" }),
            b.pathJoin(&.{ src_zig, "render/graph_simple/include" }),
            b.pathJoin(&.{ src_zig, "render/extraction_default/include" }),
            b.pathJoin(&.{ src_zig, "tasks/job_inline/include" }),
            b.pathJoin(&.{ src_zig, "tasks/async_inline/include" }),
            b.pathJoin(&.{ src_zig, "render/texture_target/include" }),
            b.pathJoin(&.{ src_zig, "render/renderdoc_target/include" }),
            b.pathJoin(&.{ src_zig, "render/webgpu/include" }),
            b.pathJoin(&.{ src_zig, "render/service/include" }),
            b.pathJoin(&.{ src_zig, "render/binder_grouped/include" }),
            b.pathJoin(&.{ src_zig, "render/view_space/include" }),
            b.pathJoin(&.{ src_zig, "render/camera/include" }),
            b.pathJoin(&.{ src_zig, "render/scene/include" }),
            b.pathJoin(&.{ src_zig, "render/frame/include" }),
            b.pathJoin(&.{ src_zig, "render/cluster/include" }),
            b.pathJoin(&.{ src_zig, "render/gbuffer/include" }),
            b.pathJoin(&.{ src_zig, "render/deferred_lighting/include" }),
            b.pathJoin(&.{ src_zig, "render/tonemap/include" }),
            b.pathJoin(&.{ src_zig, "render/shadow/include" }),
            b.pathJoin(&.{ src_zig, "render/ui/include" }),
            b.pathJoin(&.{ src_c, "asset" }),
            b.pathJoin(&.{ src_c, "logger" }),
            b.pathJoin(&.{ src_zig, "ecs/flecs/include" }),
            b.pathJoin(&.{ src_c, "scheduling" }),
            b.pathJoin(&.{ src_c, "scheduling" }),
            b.pathJoin(&.{ src_c, "assembly" }),
            b.pathJoin(&.{ src_c, "tasks" }),
            b.pathJoin(&.{ src_c, "configuration" }),
            b.pathJoin(&.{ src_c, "tasks" }),
            b.pathJoin(&.{ src_zig, "scheduling/scheduler/include" }),
            b.pathJoin(&.{ src_zig, "scheduling/schedule/include" }),
            b.pathJoin(&.{ src_c, "asset" }),
            b.pathJoin(&.{ src_c, "framework" }),
            b.pathJoin(&.{ src_zig, "framework/include" }),
            vcpkg_include,
            b.pathJoin(&.{ src_c, "io" }),
            b.pathJoin(&.{ src_c, "io" }),
            b.pathJoin(&.{ src_zig, "io/file_system_std/include" }),
            b.pathJoin(&.{ src_zig, "io/std/include" }),
            b.pathJoin(&.{ src_zig, "configuration/include" }),
        }),
        .libs = joinPaths(b, &.{
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_gpu_render_target_texture") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_gpu_render_target_renderdoc") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_gpu_device_webgpu") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_service") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_binder_grouped") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_view_space") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_camera") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_scene") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_frame") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_shadow") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_cluster") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_gbuffer") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_deferred_lighting") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_tonemap") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_ecs_flecs") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_job_system_inline") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_async_inline") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_scheduler") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_schedule") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_extraction_default") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_graph_simple") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_file_system_std") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_io_std") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_configuration") }),
        }),
        .@"link-m" = true,
    }, &.{ctx.plugins_step});

    const desktop_include_dirs = joinPaths(b, &.{
        b.pathJoin(&.{ src_c, "asset" }),
        b.pathJoin(&.{ src_c, "audio" }),
        b.pathJoin(&.{ src_c, "configuration" }),
        b.pathJoin(&.{ src_c, "ecs" }),
        b.pathJoin(&.{ src_c, "io" }),
        b.pathJoin(&.{ src_c, "framework" }),
        b.pathJoin(&.{ src_c, "input" }),
        b.pathJoin(&.{ src_c, "io" }),
        b.pathJoin(&.{ src_c, "logger" }),
        b.pathJoin(&.{ src_c, "math" }),
        b.pathJoin(&.{ src_c, "physics" }),
        b.pathJoin(&.{ src_c, "render" }),
        b.pathJoin(&.{ src_c, "resource_cache" }),
        b.pathJoin(&.{ src_c, "result" }),
        b.pathJoin(&.{ src_c, "scheduling" }),
        b.pathJoin(&.{ src_c, "scheduling" }),
        b.pathJoin(&.{ src_c, "assembly" }),
        b.pathJoin(&.{ src_c, "tasks" }),
        b.pathJoin(&.{ src_c, "configuration" }),
        b.pathJoin(&.{ src_c, "tasks" }),
        b.pathJoin(&.{ src_c, "ecs" }),
        b.pathJoin(&.{ src_c, "asset" }),
        b.pathJoin(&.{ src_c, "render" }),
        b.pathJoin(&.{ src_c, "window" }),
        b.pathJoin(&.{ root, "src/sdk/c" }),
        b.pathJoin(&.{ src_zig, "window/glfw/include" }),
        b.pathJoin(&.{ src_zig, "input/default/include" }),
        b.pathJoin(&.{ src_zig, "io/std/include" }),
        b.pathJoin(&.{ src_zig, "io/file_system_std/include" }),
        b.pathJoin(&.{ src_zig, "tasks/job_enki/include" }),
        b.pathJoin(&.{ src_zig, "tasks/async_enki/include" }),
        b.pathJoin(&.{ src_c, "tasks" }),
        b.pathJoin(&.{ src_c, "assembly" }),
        b.pathJoin(&.{ src_c, "scheduling" }),
        b.pathJoin(&.{ src_zig, "assembly/default/include" }),
        b.pathJoin(&.{ src_zig, "assembly/toml/include" }),
        b.pathJoin(&.{ src_zig, "assembly/templates/include" }),
        b.pathJoin(&.{ src_zig, "scheduling/runner_window/include" }),
        b.pathJoin(&.{ src_zig, "ecs/flecs/include" }),
        b.pathJoin(&.{ src_zig, "scheduling/scheduler/include" }),
        b.pathJoin(&.{ src_zig, "scheduling/schedule/include" }),
        b.pathJoin(&.{ src_zig, "framework/include" }),
        b.pathJoin(&.{ src_zig, "configuration/include" }),
        b.pathJoin(&.{ src_zig, "configuration/toml/include" }),
        b.pathJoin(&.{ src_zig, "audio/miniaudio/include" }),
        b.pathJoin(&.{ src_zig, "audio/module/include" }),
        b.pathJoin(&.{ src_zig, "asset/text_stb_truetype/include" }),
        b.pathJoin(&.{ src_zig, "physics/box2d/include" }),
        b.pathJoin(&.{ src_zig, "physics/body2d/include" }),
        b.pathJoin(&.{ src_zig, "render/extraction_default/include" }),
        b.pathJoin(&.{ src_c, "render" }),
        b.pathJoin(&.{ src_c, "render" }),
        b.pathJoin(&.{ src_zig, "render/graph_simple/include" }),
        b.pathJoin(&.{ src_zig, "render/webgpu/include" }),
        b.pathJoin(&.{ src_zig, "render/service/include" }),
        b.pathJoin(&.{ src_zig, "render/binder_grouped/include" }),
        b.pathJoin(&.{ src_zig, "render/view_space/include" }),
        b.pathJoin(&.{ src_zig, "render/camera/include" }),
        b.pathJoin(&.{ src_zig, "render/scene/include" }),
        b.pathJoin(&.{ src_zig, "render/frame/include" }),
        b.pathJoin(&.{ src_zig, "render/gbuffer/include" }),
        b.pathJoin(&.{ src_zig, "render/deferred_lighting/include" }),
        b.pathJoin(&.{ src_zig, "render/forward/include" }),
        b.pathJoin(&.{ src_zig, "render/tonemap/include" }),
        b.pathJoin(&.{ src_zig, "render/ui/include" }),
        b.pathJoin(&.{ src_zig, "common/include" }),
        vcpkg_include,
    });
    const desktop_libs = joinPaths(b, &.{
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_window_glfw") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_input_default") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_io_std") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_file_system_std") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_job_system_enki") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_async_enki") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_ecs_flecs") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_scheduler") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_schedule") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_framework") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_configuration") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_configuration_toml") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_audio_miniaudio") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_audio_module") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_text_stb_truetype") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_physics_2d_box2d") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_physics_body2d") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_extraction_default") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_graph_simple") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_gpu_device_webgpu") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_service") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_binder_grouped") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_view_space") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_camera") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_scene") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_frame") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_gbuffer") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_deferred_lighting") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_forward") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_tonemap") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_ui") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_assembly_default") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_assembly_toml") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_composition_templates") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_runner_window") }),
    });
    const pong = ctx.example("c_pong", .{
        .target = target,
        .optimize = optimize,
        .@"include-dirs" = desktop_include_dirs,
        .libs = desktop_libs,
    }, &.{ctx.plugins_step});
    const breakout = ctx.example("c_breakout", .{
        .target = target,
        .optimize = optimize,
        .@"include-dirs" = desktop_include_dirs,
        .libs = desktop_libs,
    }, &.{ctx.plugins_step});
    const pong_dir = b.pathJoin(&.{ root, "examples/c/pong" });
    b.getInstallStep().dependOn(&b.addInstallFile(.{ .cwd_relative = b.pathJoin(&.{ pong_dir, "Project" }) }, "bin/pong/Project").step);
    b.getInstallStep().dependOn(&b.addInstallDirectory(.{ .source_dir = .{ .cwd_relative = b.pathJoin(&.{ pong_dir, "scenes" }) }, .install_dir = .bin, .install_subdir = "pong/scenes" }).step);
    b.getInstallStep().dependOn(&b.addInstallDirectory(.{ .source_dir = .{ .cwd_relative = b.pathJoin(&.{ root, "examples/assets/sounds" }) }, .install_dir = .bin, .install_subdir = "pong/assets/sounds" }).step);
    b.getInstallStep().dependOn(&b.addInstallFile(b.dependency("liberation_fonts", .{}).path("LiberationSans-Regular.ttf"), "bin/pong/assets/fonts/LiberationSans-Regular.ttf").step);
    const breakout_dir = b.pathJoin(&.{ root, "examples/c/breakout" });
    b.getInstallStep().dependOn(&b.addInstallFile(.{ .cwd_relative = b.pathJoin(&.{ breakout_dir, "Project" }) }, "bin/breakout/Project").step);
    b.getInstallStep().dependOn(&b.addInstallDirectory(.{ .source_dir = .{ .cwd_relative = b.pathJoin(&.{ breakout_dir, "scenes" }) }, .install_dir = .bin, .install_subdir = "breakout/scenes" }).step);
    b.getInstallStep().dependOn(&b.addInstallFile(b.dependency("liberation_fonts", .{}).path("LiberationSans-Regular.ttf"), "bin/breakout/assets/fonts/LiberationSans-Regular.ttf").step);

    const headless_include_dirs = joinPaths(b, &.{
        b.pathJoin(&.{ src_c, "assembly" }),
        b.pathJoin(&.{ src_c, "tasks" }),
        b.pathJoin(&.{ src_c, "asset" }),
        b.pathJoin(&.{ src_c, "audio" }),
        b.pathJoin(&.{ src_c, "tasks" }),
        b.pathJoin(&.{ src_c, "configuration" }),
        b.pathJoin(&.{ src_c, "ecs" }),
        b.pathJoin(&.{ src_c, "render" }),
        b.pathJoin(&.{ src_c, "io" }),
        b.pathJoin(&.{ src_c, "framework" }),
        b.pathJoin(&.{ src_c, "input" }),
        b.pathJoin(&.{ src_c, "io" }),
        b.pathJoin(&.{ src_c, "tasks" }),
        b.pathJoin(&.{ src_c, "logger" }),
        b.pathJoin(&.{ src_c, "math" }),
        b.pathJoin(&.{ src_c, "assembly" }),
        b.pathJoin(&.{ src_c, "physics" }),
        b.pathJoin(&.{ src_c, "render" }),
        b.pathJoin(&.{ src_c, "render" }),
        b.pathJoin(&.{ src_c, "resource_cache" }),
        b.pathJoin(&.{ src_c, "result" }),
        b.pathJoin(&.{ src_c, "scheduling" }),
        b.pathJoin(&.{ src_c, "scheduling" }),
        b.pathJoin(&.{ src_c, "scheduling" }),
        b.pathJoin(&.{ src_c, "configuration" }),
        b.pathJoin(&.{ src_c, "ecs" }),
        b.pathJoin(&.{ src_c, "asset" }),
        b.pathJoin(&.{ src_c, "render" }),
        b.pathJoin(&.{ src_c, "window" }),
        b.pathJoin(&.{ root, "src/sdk/c" }),
        b.pathJoin(&.{ src_zig, "assembly/default/include" }),
        b.pathJoin(&.{ src_zig, "assembly/templates/include" }),
        b.pathJoin(&.{ src_zig, "tasks/async_enki/include" }),
        b.pathJoin(&.{ src_zig, "configuration/include" }),
        b.pathJoin(&.{ src_zig, "configuration/toml/include" }),
        b.pathJoin(&.{ src_zig, "ecs/flecs/include" }),
        b.pathJoin(&.{ src_zig, "io/file_system_std/include" }),
        b.pathJoin(&.{ src_zig, "framework/include" }),
        b.pathJoin(&.{ src_zig, "input/default/include" }),
        b.pathJoin(&.{ src_zig, "io/std/include" }),
        b.pathJoin(&.{ src_zig, "tasks/job_enki/include" }),
        b.pathJoin(&.{ src_zig, "physics/body2d/include" }),
        b.pathJoin(&.{ src_zig, "render/scene/include" }),
        b.pathJoin(&.{ src_zig, "render/ui/include" }),
        b.pathJoin(&.{ src_zig, "audio/module/include" }),
        b.pathJoin(&.{ src_zig, "audio/miniaudio/include" }),
        b.pathJoin(&.{ src_zig, "physics/box2d/include" }),
        b.pathJoin(&.{ src_zig, "scheduling/runner_headless/include" }),
        b.pathJoin(&.{ src_zig, "scheduling/schedule/include" }),
        b.pathJoin(&.{ src_zig, "scheduling/scheduler/include" }),
        b.pathJoin(&.{ src_zig, "common/include" }),
    });
    const headless_libs = joinPaths(b, &.{
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_assembly_default") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_composition_templates") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_async_enki") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_configuration") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_configuration_toml") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_ecs_flecs") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_file_system_std") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_framework") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_input_default") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_io_std") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_job_system_enki") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_physics_2d_box2d") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_physics_body2d") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_scene") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_ui") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_audio_module") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_audio_miniaudio") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_runner_headless") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_schedule") }),
        b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_scheduler") }),
    });
    const pong_headless = ctx.example("c_pong_headless", .{
        .target = target,
        .optimize = optimize,
        .game = pong_dir,
        .@"include-dirs" = headless_include_dirs,
        .libs = headless_libs,
    }, &.{ctx.plugins_step});
    const pong_headless_dir = b.pathJoin(&.{ root, "tests/integration/c/pong_headless" });
    const pong_headless_files = [_]*std.Build.Step{
        &b.addInstallDirectory(.{ .source_dir = .{ .cwd_relative = b.pathJoin(&.{ root, "examples/assets/sounds" }) }, .install_dir = .bin, .install_subdir = "pong_headless/assets/sounds" }).step,
        &b.addInstallFile(.{ .cwd_relative = b.pathJoin(&.{ pong_headless_dir, "Project" }) }, "bin/pong_headless/Project").step,
        &b.addInstallDirectory(.{ .source_dir = .{ .cwd_relative = b.pathJoin(&.{ pong_dir, "scenes" }) }, .install_dir = .bin, .install_subdir = "pong_headless/scenes" }).step,
    };
    const pong_headless_run = b.addSystemCommand(&.{b.getInstallPath(.bin, b.fmt("c_pong_headless{s}", .{ctx.exe_suffix}))});
    pong_headless_run.expectExitCode(0);
    pong_headless_run.step.dependOn(&pong_headless.step);
    for (pong_headless_files) |f| {
        b.getInstallStep().dependOn(f);
        pong_headless_run.step.dependOn(f);
    }
    ctx.test_step.dependOn(&pong_headless_run.step);
    ctx.coverC("c_pong_headless", pong_headless, &.{}, &pong_headless_files);

    const breakout_headless = ctx.example("c_breakout_headless", .{
        .target = target,
        .optimize = optimize,
        .game = breakout_dir,
        .@"include-dirs" = headless_include_dirs,
        .libs = headless_libs,
    }, &.{ctx.plugins_step});
    const breakout_headless_dir = b.pathJoin(&.{ root, "tests/integration/c/breakout_headless" });
    const breakout_headless_files = [_]*std.Build.Step{
        &b.addInstallFile(.{ .cwd_relative = b.pathJoin(&.{ breakout_headless_dir, "Project" }) }, "bin/breakout_headless/Project").step,
        &b.addInstallDirectory(.{ .source_dir = .{ .cwd_relative = b.pathJoin(&.{ breakout_dir, "scenes" }) }, .install_dir = .bin, .install_subdir = "breakout_headless/scenes" }).step,
    };
    const breakout_headless_run = b.addSystemCommand(&.{b.getInstallPath(.bin, b.fmt("c_breakout_headless{s}", .{ctx.exe_suffix}))});
    breakout_headless_run.expectExitCode(0);
    breakout_headless_run.step.dependOn(&breakout_headless.step);
    for (breakout_headless_files) |f| {
        b.getInstallStep().dependOn(f);
        breakout_headless_run.step.dependOn(f);
    }
    ctx.test_step.dependOn(&breakout_headless_run.step);
    ctx.coverC("c_breakout_headless", breakout_headless, &.{}, &breakout_headless_files);

    const engine_headless = ctx.example("c_engine_headless", .{
        .target = target,
        .optimize = optimize,
        .@"include-dirs" = headless_include_dirs,
        .libs = headless_libs,
    }, &.{ctx.plugins_step});
    const engine_headless_dir = b.pathJoin(&.{ root, "tests/integration/c/engine_headless" });
    const scene_files = b.addInstallDirectory(.{ .source_dir = .{ .cwd_relative = b.pathJoin(&.{ engine_headless_dir, "scenes/scenes" }) }, .install_dir = .bin, .install_subdir = "engine_headless/scenes/scenes" });
    for ([_][]const u8{ "input", "physics", "scenes", "text" }) |scenario| {
        const run = b.addSystemCommand(&.{ b.getInstallPath(.bin, b.fmt("c_engine_headless{s}", .{ctx.exe_suffix})), scenario });
        run.expectExitCode(0);
        run.step.dependOn(&engine_headless.step);
        const project = &b.addInstallFile(.{ .cwd_relative = b.pathJoin(&.{ engine_headless_dir, scenario, "Project" }) }, b.fmt("bin/engine_headless/{s}/Project", .{scenario})).step;
        b.getInstallStep().dependOn(project);
        run.step.dependOn(project);
        ctx.test_step.dependOn(&run.step);
        ctx.coverC(b.fmt("c_engine_headless_{s}", .{scenario}), engine_headless, &.{scenario}, &.{ project, &scene_files.step });
    }
    b.getInstallStep().dependOn(&scene_files.step);
    ctx.test_step.dependOn(&scene_files.step);

    const golden_dir = b.pathJoin(&.{ root, "tests/visual/golden_capture" });
    const golden_capture = ctx.example("c_golden_capture", .{
        .target = target,
        .optimize = optimize,
        .game = b.pathJoin(&.{ root, "examples/c/pong" }),
        .@"include-dirs" = joinPaths(b, &.{
            b.pathJoin(&.{ src_c, "asset" }),
            b.pathJoin(&.{ src_c, "audio" }),
            b.pathJoin(&.{ src_c, "configuration" }),
            b.pathJoin(&.{ src_c, "ecs" }),
            b.pathJoin(&.{ src_c, "io" }),
            b.pathJoin(&.{ src_c, "framework" }),
            b.pathJoin(&.{ src_c, "input" }),
            b.pathJoin(&.{ src_c, "io" }),
            b.pathJoin(&.{ src_c, "logger" }),
            b.pathJoin(&.{ src_c, "math" }),
            b.pathJoin(&.{ src_c, "physics" }),
            b.pathJoin(&.{ src_c, "render" }),
            b.pathJoin(&.{ src_c, "resource_cache" }),
            b.pathJoin(&.{ src_c, "result" }),
            b.pathJoin(&.{ src_c, "scheduling" }),
            b.pathJoin(&.{ src_c, "scheduling" }),
            b.pathJoin(&.{ src_c, "assembly" }),
            b.pathJoin(&.{ src_c, "tasks" }),
            b.pathJoin(&.{ src_c, "configuration" }),
            b.pathJoin(&.{ src_c, "tasks" }),
            b.pathJoin(&.{ src_c, "ecs" }),
            b.pathJoin(&.{ src_c, "asset" }),
            b.pathJoin(&.{ src_c, "render" }),
            b.pathJoin(&.{ src_c, "window" }),
            b.pathJoin(&.{ root, "src/sdk/c" }),
            b.pathJoin(&.{ src_zig, "window/glfw/include" }),
            b.pathJoin(&.{ src_zig, "input/default/include" }),
            b.pathJoin(&.{ src_zig, "io/std/include" }),
            b.pathJoin(&.{ src_zig, "io/file_system_std/include" }),
            b.pathJoin(&.{ src_zig, "tasks/job_enki/include" }),
            b.pathJoin(&.{ src_zig, "tasks/async_enki/include" }),
            b.pathJoin(&.{ src_c, "tasks" }),
            b.pathJoin(&.{ src_c, "assembly" }),
            b.pathJoin(&.{ src_c, "scheduling" }),
            b.pathJoin(&.{ src_zig, "assembly/default/include" }),
            b.pathJoin(&.{ src_zig, "assembly/toml/include" }),
            b.pathJoin(&.{ src_zig, "assembly/templates/include" }),
            b.pathJoin(&.{ src_zig, "scheduling/runner_window/include" }),
            b.pathJoin(&.{ src_zig, "ecs/flecs/include" }),
            b.pathJoin(&.{ src_zig, "scheduling/scheduler/include" }),
            b.pathJoin(&.{ src_zig, "scheduling/schedule/include" }),
            b.pathJoin(&.{ src_zig, "framework/include" }),
            b.pathJoin(&.{ src_zig, "configuration/include" }),
            b.pathJoin(&.{ src_zig, "configuration/toml/include" }),
            b.pathJoin(&.{ src_zig, "audio/miniaudio/include" }),
            b.pathJoin(&.{ src_zig, "audio/module/include" }),
            b.pathJoin(&.{ src_zig, "asset/text_stb_truetype/include" }),
            b.pathJoin(&.{ src_zig, "physics/box2d/include" }),
            b.pathJoin(&.{ src_zig, "physics/body2d/include" }),
            b.pathJoin(&.{ src_zig, "render/extraction_default/include" }),
            b.pathJoin(&.{ src_c, "render" }),
            b.pathJoin(&.{ src_c, "render" }),
            b.pathJoin(&.{ src_zig, "render/graph_simple/include" }),
            b.pathJoin(&.{ src_zig, "render/webgpu/include" }),
            b.pathJoin(&.{ src_zig, "render/service/include" }),
            b.pathJoin(&.{ src_zig, "render/binder_grouped/include" }),
            b.pathJoin(&.{ src_zig, "render/view_space/include" }),
            b.pathJoin(&.{ src_zig, "render/camera/include" }),
            b.pathJoin(&.{ src_zig, "render/scene/include" }),
            b.pathJoin(&.{ src_zig, "render/frame/include" }),
            b.pathJoin(&.{ src_zig, "render/gbuffer/include" }),
            b.pathJoin(&.{ src_zig, "render/deferred_lighting/include" }),
            b.pathJoin(&.{ src_zig, "render/forward/include" }),
            b.pathJoin(&.{ src_zig, "render/tonemap/include" }),
            b.pathJoin(&.{ src_zig, "render/ui/include" }),
            b.pathJoin(&.{ src_zig, "common/include" }),
            vcpkg_include,
            b.pathJoin(&.{ src_zig, "render/scene/include" }),
            b.pathJoin(&.{ src_zig, "render/texture_target/include" }),
            b.pathJoin(&.{ src_zig, "scheduling/runner_headless/include" }),
            b.pathJoin(&.{ src_zig, "render/shadow/include" }),
            b.pathJoin(&.{ src_zig, "render/skybox/include" }),
            b.pathJoin(&.{ src_zig, "render/cluster/include" }),
            b.pathJoin(&.{ src_zig, "assembly/default/include" }),
            b.pathJoin(&.{ src_zig, "assembly/templates/include" }),
        }),
        .libs = joinPaths(b, &.{
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_window_glfw") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_input_default") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_io_std") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_file_system_std") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_job_system_enki") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_async_enki") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_ecs_flecs") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_scheduler") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_schedule") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_framework") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_configuration") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_configuration_toml") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_audio_miniaudio") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_audio_module") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_text_stb_truetype") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_physics_2d_box2d") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_physics_body2d") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_extraction_default") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_graph_simple") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_gpu_device_webgpu") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_service") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_binder_grouped") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_view_space") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_camera") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_scene") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_frame") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_gbuffer") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_deferred_lighting") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_forward") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_tonemap") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_ui") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_assembly_default") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_assembly_toml") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_composition_templates") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_runner_window") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_runner_headless") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_gpu_render_target_texture") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_shadow") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_skybox") }),
            b.pathJoin(&.{ lib_dir, libFileName(b, target, "ke_render_cluster") }),
        }),
    }, &.{ctx.plugins_step});
    const golden_scenes = b.addInstallDirectory(.{ .source_dir = .{ .cwd_relative = b.pathJoin(&.{ golden_dir, "scenes" }) }, .install_dir = .bin, .install_subdir = "golden_scenes" });
    b.getInstallStep().dependOn(&golden_scenes.step);
    b.getInstallStep().dependOn(&b.addInstallDirectory(.{ .source_dir = .{ .cwd_relative = b.pathJoin(&.{ root, "examples/c/pong/scenes" }) }, .install_dir = .bin, .install_subdir = "golden_scenes/pong/scenes" }).step);
    for ([_][]const u8{ "pong", "ui_text" }) |name| {
        b.getInstallStep().dependOn(&b.addInstallFile(b.dependency("liberation_fonts", .{}).path("LiberationSans-Regular.ttf"), b.fmt("bin/golden_scenes/{s}/assets/fonts/LiberationSans-Regular.ttf", .{name})).step);
    }

    const cdelta_step = b.step("cdelta", "Build the CΔ programs with cdc, from the c-delta submodule");
    if (target.query.isNative()) {
        const cdelta_pong_dir = b.pathJoin(&.{ root, "examples/cdelta/games/pong" });
        const cdelta_pong = ctx.cdelta("cdelta_pong", "examples/cdelta/games/pong/Pong.csproj");
        cdelta_step.dependOn(&cdelta_pong.step);
        const cdelta_pong_files = [_]*std.Build.Step{
            &b.addInstallFile(.{ .cwd_relative = b.pathJoin(&.{ cdelta_pong_dir, "Project" }) }, "bin/cdelta_pong_project/Project").step,
            &b.addInstallDirectory(.{ .source_dir = .{ .cwd_relative = b.pathJoin(&.{ cdelta_pong_dir, "scenes" }) }, .install_dir = .bin, .install_subdir = "cdelta_pong_project/scenes" }).step,
            &b.addInstallDirectory(.{ .source_dir = .{ .cwd_relative = b.pathJoin(&.{ root, "examples/assets/sounds" }) }, .install_dir = .bin, .install_subdir = "cdelta_pong_project/assets/sounds" }).step,
            &b.addInstallFile(b.dependency("liberation_fonts", .{}).path("LiberationSans-Regular.ttf"), "bin/cdelta_pong_project/assets/fonts/LiberationSans-Regular.ttf").step,
        };
        for (cdelta_pong_files) |f| b.getInstallStep().dependOn(f);

        const cdelta_headless_dir = b.pathJoin(&.{ root, "tests/integration/cdelta/pong_headless" });
        const cdelta_headless = ctx.cdelta("cdelta_pong_headless", "tests/integration/cdelta/pong_headless/PongHeadless.csproj");
        cdelta_headless.step.dependOn(&cdelta_pong.step);
        cdelta_step.dependOn(&cdelta_headless.step);
        const cdelta_headless_files = [_]*std.Build.Step{
            &b.addInstallFile(.{ .cwd_relative = b.pathJoin(&.{ cdelta_headless_dir, "Project" }) }, "bin/cdelta_pong_headless_project/Project").step,
            &b.addInstallDirectory(.{ .source_dir = .{ .cwd_relative = b.pathJoin(&.{ cdelta_pong_dir, "scenes" }) }, .install_dir = .bin, .install_subdir = "cdelta_pong_headless_project/scenes" }).step,
            &b.addInstallDirectory(.{ .source_dir = .{ .cwd_relative = b.pathJoin(&.{ root, "examples/assets/sounds" }) }, .install_dir = .bin, .install_subdir = "cdelta_pong_headless_project/assets/sounds" }).step,
        };
        const cdelta_headless_run = b.addSystemCommand(&.{b.getInstallPath(.bin, b.fmt("cdelta_pong_headless{s}", .{ctx.exe_suffix}))});
        cdelta_headless_run.expectExitCode(0);
        cdelta_headless_run.step.dependOn(&cdelta_headless.step);
        for (cdelta_headless_files) |f| {
            b.getInstallStep().dependOn(f);
            cdelta_headless_run.step.dependOn(f);
        }
        ctx.test_step.dependOn(&cdelta_headless_run.step);

        const cdelta_breakout_dir = b.pathJoin(&.{ root, "examples/cdelta/games/breakout" });
        const cdelta_breakout_scenes = b.pathJoin(&.{ root, "examples/c/breakout/scenes" });
        const cdelta_breakout = ctx.cdelta("cdelta_breakout", "examples/cdelta/games/breakout/Breakout.csproj");
        cdelta_breakout.step.dependOn(&cdelta_headless.step);
        cdelta_step.dependOn(&cdelta_breakout.step);
        const cdelta_breakout_files = [_]*std.Build.Step{
            &b.addInstallFile(.{ .cwd_relative = b.pathJoin(&.{ cdelta_breakout_dir, "Project" }) }, "bin/cdelta_breakout_project/Project").step,
            &b.addInstallDirectory(.{ .source_dir = .{ .cwd_relative = cdelta_breakout_scenes }, .install_dir = .bin, .install_subdir = "cdelta_breakout_project/scenes" }).step,
            &b.addInstallFile(b.dependency("liberation_fonts", .{}).path("LiberationSans-Regular.ttf"), "bin/cdelta_breakout_project/assets/fonts/LiberationSans-Regular.ttf").step,
        };
        for (cdelta_breakout_files) |f| b.getInstallStep().dependOn(f);

        const cdelta_breakout_headless_dir = b.pathJoin(&.{ root, "tests/integration/cdelta/breakout_headless" });
        const cdelta_breakout_headless = ctx.cdelta("cdelta_breakout_headless", "tests/integration/cdelta/breakout_headless/BreakoutHeadless.csproj");
        cdelta_breakout_headless.step.dependOn(&cdelta_breakout.step);
        cdelta_step.dependOn(&cdelta_breakout_headless.step);
        const cdelta_breakout_headless_files = [_]*std.Build.Step{
            &b.addInstallFile(.{ .cwd_relative = b.pathJoin(&.{ cdelta_breakout_headless_dir, "Project" }) }, "bin/cdelta_breakout_headless_project/Project").step,
            &b.addInstallDirectory(.{ .source_dir = .{ .cwd_relative = cdelta_breakout_scenes }, .install_dir = .bin, .install_subdir = "cdelta_breakout_headless_project/scenes" }).step,
        };
        const cdelta_breakout_headless_run = b.addSystemCommand(&.{b.getInstallPath(.bin, b.fmt("cdelta_breakout_headless{s}", .{ctx.exe_suffix}))});
        cdelta_breakout_headless_run.expectExitCode(0);
        cdelta_breakout_headless_run.step.dependOn(&cdelta_breakout_headless.step);
        for (cdelta_breakout_headless_files) |f| {
            b.getInstallStep().dependOn(f);
            cdelta_breakout_headless_run.step.dependOn(f);
        }
        ctx.test_step.dependOn(&cdelta_breakout_headless_run.step);
    }
    b.getInstallStep().dependOn(cdelta_step);
    const all_examples = [_]*std.Build.Step.InstallArtifact{
        demo15, demo16, pong, breakout, pong_headless, breakout_headless, engine_headless, golden_capture,
    };
    for (all_examples) |e| b.getInstallStep().dependOn(&e.step);
    installSdk(&ctx, src_c, b.pathJoin(&.{ root, "src/sdk/c" }), b.pathJoin(&.{ src_zig, "common/include" }));
    ctx.mergeCoverage();
}

/// Makes the install prefix a C SDK: every contract, factory and SDK header under `include/`, and
/// beside the libraries a CMake package (`lib/cmake/KernelEngine`) and pkg-config files
/// (`lib/pkgconfig`) naming each of them.
fn installSdk(ctx: *Ctx, src_c: []const u8, sdk_include: []const u8, common_include: []const u8) void {
    const b = ctx.b;
    var include_dirs: std.ArrayList([]const u8) = .empty;
    var threaded: std.Io.Threaded = .init(b.allocator, .{});
    defer threaded.deinit();
    const io = threaded.io();
    var domains = std.Io.Dir.openDirAbsolute(io, src_c, .{ .iterate = true }) catch @panic("src/c cannot be read");
    defer domains.close(io);
    var it = domains.iterate();
    while (it.next(io) catch null) |entry| {
        if (entry.kind == .directory) include_dirs.append(b.allocator, b.pathJoin(&.{ src_c, entry.name })) catch @panic("OOM");
    }
    include_dirs.appendSlice(b.allocator, ctx.plugin_includes.items) catch @panic("OOM");
    include_dirs.appendSlice(b.allocator, &.{ sdk_include, common_include }) catch @panic("OOM");
    for (include_dirs.items) |dir| {
        std.Io.Dir.accessAbsolute(io, dir, .{}) catch continue;
        b.getInstallStep().dependOn(&b.addInstallDirectory(.{ .source_dir = .{ .cwd_relative = dir }, .install_dir = .header, .install_subdir = "", .include_extensions = &.{".h"} }).step);
    }

    var cmake: std.Io.Writer.Allocating = .init(b.allocator);
    const w = &cmake.writer;
    w.writeAll(
        \\get_filename_component(_ke_prefix "${CMAKE_CURRENT_LIST_DIR}/../../.." ABSOLUTE)
        \\if(NOT TARGET KernelEngine::headers)
        \\  add_library(KernelEngine::headers INTERFACE IMPORTED)
        \\  set_target_properties(KernelEngine::headers PROPERTIES INTERFACE_INCLUDE_DIRECTORIES "${_ke_prefix}/include")
        \\endif()
        \\
    ) catch @panic("OOM");
    var pkgconfig = b.addWriteFiles();
    _ = pkgconfig.add("kernel_engine.pc",
        \\prefix=${pcfiledir}/../..
        \\includedir=${prefix}/include
        \\
        \\Name: kernel_engine
        \\Description: The headers of the KernelEngine C SDK
        \\Version: 0.1.0
        \\Cflags: -I${includedir}
        \\
    );
    for (ctx.libraries.items) |lib| {
        w.print(
            \\if(NOT TARGET KernelEngine::{0s})
            \\  add_library(KernelEngine::{0s} SHARED IMPORTED)
            \\  if(WIN32)
            \\    set_target_properties(KernelEngine::{0s} PROPERTIES IMPORTED_LOCATION "${{_ke_prefix}}/bin/{0s}.dll" IMPORTED_IMPLIB "${{_ke_prefix}}/lib/{0s}.lib")
            \\  else()
            \\    set_target_properties(KernelEngine::{0s} PROPERTIES IMPORTED_LOCATION "${{_ke_prefix}}/lib/${{CMAKE_SHARED_LIBRARY_PREFIX}}{0s}${{CMAKE_SHARED_LIBRARY_SUFFIX}}")
            \\  endif()
            \\  set_target_properties(KernelEngine::{0s} PROPERTIES INTERFACE_LINK_LIBRARIES KernelEngine::headers)
            \\endif()
            \\
        , .{lib}) catch @panic("OOM");
        _ = pkgconfig.add(b.fmt("kernel_engine-{s}.pc", .{lib}), b.fmt(
            \\prefix=${{pcfiledir}}/../..
            \\libdir=${{prefix}}/lib
            \\
            \\Name: kernel_engine-{0s}
            \\Description: The {0s} library of the KernelEngine C SDK
            \\Version: 0.1.0
            \\Requires: kernel_engine
            \\Libs: -L${{libdir}} -l{0s} -Wl,-rpath,${{libdir}}
            \\
        , .{lib}));
    }
    w.writeAll("unset(_ke_prefix)\n") catch @panic("OOM");
    const config = b.addWriteFiles().add("KernelEngineConfig.cmake", cmake.written());
    b.getInstallStep().dependOn(&b.addInstallFileWithDir(config, .lib, "cmake/KernelEngine/KernelEngineConfig.cmake").step);
    b.getInstallStep().dependOn(&b.addInstallDirectory(.{ .source_dir = pkgconfig.getDirectory(), .install_dir = .lib, .install_subdir = "pkgconfig" }).step);
}

const Tests = enum { has_tests, no_tests };

const Coverage = enum { measured, generated };

const Ctx = struct {
    b: *std.Build,
    root: []const u8,
    prefix: []const u8,
    vcpkg_step: *std.Build.Step,
    slangc: std.Build.LazyPath,
    plugins_step: *std.Build.Step,
    cdelta_tool: *std.Build.Step,
    libraries_step: *std.Build.Step,
    test_step: *std.Build.Step,
    docs_step: *std.Build.Step,
    exe_suffix: []const u8,
    kcov: ?std.Build.LazyPath,
    libraries: std.ArrayList([]const u8) = .empty,
    plugin_includes: std.ArrayList([]const u8) = .empty,
    coverage_reports: std.ArrayList(std.Build.LazyPath) = .empty,

    fn addSlangInputs(ctx: *Ctx, run: *std.Build.Step.Run, dir_path: []const u8) void {
        const b = ctx.b;
        var threaded: std.Io.Threaded = .init(b.allocator, .{});
        defer threaded.deinit();
        const io = threaded.io();
        var dir = std.Io.Dir.openDirAbsolute(io, dir_path, .{ .iterate = true }) catch return;
        defer dir.close(io);
        var walker = dir.walk(b.allocator) catch @panic("OOM");
        defer walker.deinit();
        while (walker.next(io) catch null) |entry| {
            if (entry.kind != .file or !std.mem.endsWith(u8, entry.basename, ".slang")) continue;
            run.addFileInput(.{ .cwd_relative = b.pathJoin(&.{ dir_path, entry.path }) });
        }
    }

    /// Compiles one Slang entry point of the file at `input` to WGSL with `slangc`, writing its
    /// reflection beside it, both installed in `out_dir`, which a pass loads them from by logical
    /// name.
    fn shader(ctx: *Ctx, name: []const u8, stage: []const u8, entry: []const u8, input: []const u8, out_dir: []const u8, includes: []const []const u8, after: ?*std.Build.Step) *std.Build.Step.InstallFile {
        const run = ctx.compileShader(name, stage, entry, .{ .cwd_relative = input }, out_dir, includes, after);
        ctx.addSlangInputs(run.run, std.fs.path.dirname(input) orelse ".");
        return run.install;
    }

    /// The compile of one entry point of `input`, which may be a file the build generates, and
    /// the install of its output; `shader` is the form for a file of the tree.
    fn compileShader(ctx: *Ctx, name: []const u8, stage: []const u8, entry: []const u8, input: std.Build.LazyPath, out_dir: []const u8, includes: []const []const u8, after: ?*std.Build.Step) struct { run: *std.Build.Step.Run, install: *std.Build.Step.InstallFile } {
        const b = ctx.b;
        const suffix = if (std.mem.eql(u8, stage, "vertex"))
            "vs"
        else if (std.mem.eql(u8, stage, "fragment"))
            "fs"
        else
            "cs";
        const file_name = b.fmt("{s}.{s}.wgsl", .{ name, suffix });
        const run = std.Build.Step.Run.create(b, "slangc");
        run.addFileArg(ctx.slangc);
        run.addArgs(&.{ "-target", "wgsl", "-entry", entry, "-stage", stage });
        if (after) |a| run.step.dependOn(a);
        for (includes) |inc| run.addArgs(&.{ "-I", inc });
        run.addFileArg(input);
        run.addArg("-o");
        const compiled = run.addOutputFileArg(file_name);
        const reflection_name = b.fmt("{s}.{s}.json", .{ name, suffix });
        run.addArg("-reflection-json");
        const reflected = run.addOutputFileArg(reflection_name);
        for (includes) |inc| ctx.addSlangInputs(run, inc);
        run.setName(b.fmt("compile {s}.{s}.wgsl", .{ name, suffix }));

        if (!std.mem.startsWith(u8, out_dir, ctx.prefix)) @panic("shader output directory is outside the install prefix");
        const relative = std.mem.trimStart(u8, out_dir[ctx.prefix.len..], "/\\");
        const install_reflection = b.addInstallFileWithDir(reflected, .{ .custom = relative }, reflection_name);
        const install = b.addInstallFileWithDir(compiled, .{ .custom = relative }, file_name);
        install.step.dependOn(&install_reflection.step);
        return .{ .run = run, .install = install };
    }

    /// Writes the reflection of a Slang module that declares parameters and no entry point, as
    /// `<name>.json` in `out_dir`.
    fn reflection(ctx: *Ctx, name: []const u8, input: []const u8, out_dir: []const u8, includes: []const []const u8) *std.Build.Step.InstallFile {
        const b = ctx.b;
        const file_name = b.fmt("{s}.json", .{name});
        const run = std.Build.Step.Run.create(b, "slangc");
        run.addFileArg(ctx.slangc);
        run.addArgs(&.{ "-target", "wgsl" });
        for (includes) |inc| run.addArgs(&.{ "-I", inc });
        run.addFileArg(.{ .cwd_relative = input });
        run.addArg("-reflection-json");
        const reflected = run.addOutputFileArg(file_name);
        ctx.addSlangInputs(run, std.fs.path.dirname(input) orelse ".");
        for (includes) |inc| ctx.addSlangInputs(run, inc);
        run.setName(b.fmt("reflect {s}", .{name}));

        if (!std.mem.startsWith(u8, out_dir, ctx.prefix)) @panic("reflection output directory is outside the install prefix");
        const relative = std.mem.trimStart(u8, out_dir[ctx.prefix.len..], "/\\");
        return b.addInstallFileWithDir(reflected, .{ .custom = relative }, file_name);
    }

    /// Compiles every authored material × `pass`: glob every materials
    /// directory (synchronously, during graph construction), generate a wrapper
    /// binding each material into the pass's entry points, then compile the
    /// wrapper like any other pass shader. The
    /// wrapper `import`s the material by module name, so every materials dir
    /// must be on the compile include path alongside the pass's own.
    fn materialShaders(
        ctx: *Ctx,
        pass: []const u8,
        template: []const u8,
        includes: []const []const u8,
        out_dir: []const u8,
        materials_dirs: []const []const u8,
    ) []const *std.Build.Step.InstallFile {
        const b = ctx.b;
        var steps: std.ArrayList(*std.Build.Step.InstallFile) = .empty;
        const wrappers = b.addWriteFiles();

        var wrapper_includes: std.ArrayList([]const u8) = .empty;
        wrapper_includes.appendSlice(b.allocator, includes) catch @panic("OOM");
        wrapper_includes.appendSlice(b.allocator, materials_dirs) catch @panic("OOM");

        var threaded: std.Io.Threaded = .init(b.allocator, .{});
        defer threaded.deinit();
        const io = threaded.io();
        const template_text = std.Io.Dir.cwd().readFileAlloc(io, template, b.allocator, .limited(1024 * 1024)) catch |err|
            std.debug.panic("cannot read {s}: {s}", .{ template, @errorName(err) });

        for (materials_dirs) |mdir| {
            var dir = std.Io.Dir.openDirAbsolute(io, mdir, .{ .iterate = true }) catch continue;
            defer dir.close(io);
            var it = dir.iterate();
            while (it.next(io) catch null) |entry| {
                if (entry.kind != .file or !std.mem.endsWith(u8, entry.name, ".slang")) continue;
                const material_name = entry.name[0 .. entry.name.len - ".slang".len];
                const material_path = b.pathJoin(&.{ mdir, entry.name });
                const combined_name = b.fmt("{s}.{s}", .{ material_name, pass });
                const material_source = std.Io.Dir.cwd().readFileAlloc(io, material_path, b.allocator, .limited(1024 * 1024)) catch |err|
                    std.debug.panic("cannot read {s}: {s}", .{ material_path, @errorName(err) });
                const wrapper_text = std.mem.replaceOwned(u8, b.allocator, template_text, "@MATERIAL_MODULE@", material_name) catch @panic("OOM");
                const wrapper_source = std.mem.replaceOwned(u8, b.allocator, wrapper_text, "@MATERIAL_STRUCT@", materialStruct(material_path, material_source)) catch @panic("OOM");
                const wrapper = wrappers.add(b.fmt("{s}.slang", .{combined_name}), wrapper_source);

                const vs = ctx.compileShader(combined_name, "vertex", "vs_main", wrapper, out_dir, wrapper_includes.items, null).install;
                const fs = ctx.compileShader(combined_name, "fragment", "fs_main", wrapper, out_dir, wrapper_includes.items, null).install;

                steps.append(b.allocator, vs) catch @panic("OOM");
                steps.append(b.allocator, fs) catch @panic("OOM");
            }
        }
        return steps.toOwnedSlice(b.allocator) catch @panic("OOM");
    }

    /// Takes the plugin `name` as a dependency of this graph, given `args`, and installs its library
    /// under `lib`. The library is built after the ports and after `deps`, and a plugin with
    /// `.has_tests` joins the `test` step.
    fn member(ctx: *Ctx, name: []const u8, args: anytype, deps: []const *std.Build.Step, tests: Tests) *std.Build.Step.InstallArtifact {
        const b = ctx.b;
        const dependency = if (ctx.kcov) |kcov| b.dependency(name, withKcov(args, kcov)) else b.dependency(name, args);
        const artifact = dependency.artifact(name);
        artifact.step.dependOn(ctx.vcpkg_step);
        for (deps) |d| artifact.step.dependOn(d);
        orderTranslations(artifact, ctx.vcpkg_step, deps);
        const install = b.addInstallArtifact(artifact, .{ .dest_dir = .{ .override = .{ .custom = "lib" } } });
        ctx.libraries_step.dependOn(&install.step);
        ctx.libraries.append(b.allocator, artifact.name) catch @panic("OOM");
        ctx.plugin_includes.append(b.allocator, dependency.builder.pathFromRoot("include")) catch @panic("OOM");

        switch (tests) {
            .no_tests => {},
            .has_tests => {
                const own_tests = &dependency.builder.top_level_steps.get("test").?.step;
                for (own_tests.dependencies.items) |run| {
                    for (run.dependencies.items) |d| {
                        const compile = d.cast(std.Build.Step.Compile) orelse continue;
                        if (compile.step.owner == dependency.builder) orderTranslations(compile, ctx.vcpkg_step, deps);
                    }
                }
                for (own_tests.dependencies.items) |run| run.dependOn(ctx.plugins_step);
                ctx.test_step.dependOn(own_tests);
                if (ctx.kcov != null) ctx.coverage_reports.append(b.allocator, dependency.namedLazyPath("coverage")) catch @panic("OOM");
            },
        }

        return install;
    }

    /// Gives the `coverage` step one report merged by kcov from every plugin's, installed under
    /// `coverage`; without `-Dcoverage` the step says how to ask for it.
    fn mergeCoverage(ctx: *Ctx) void {
        const b = ctx.b;
        const step = b.step("coverage", "Merge every plugin's test coverage, measured by kcov, under coverage");
        const kcov = ctx.kcov orelse {
            step.dependOn(&b.addFail("the coverage step needs -Dcoverage").step);
            return;
        };
        const merge = std.Build.Step.Run.create(b, "merge coverage");
        merge.addFileArg(kcov);
        merge.addArg("--merge");
        const report = merge.addOutputDirectoryArg("coverage");
        for (ctx.coverage_reports.items) |r| merge.addDirectoryArg(r);
        step.dependOn(&b.addInstallDirectory(.{ .source_dir = report, .install_dir = .prefix, .install_subdir = "coverage" }).step);
    }

    /// Runs `exe` with `args` under kcov, measuring only the contract and SDK C under `src/c/` and
    /// `src/sdk/c/`, and gives the report to the `coverage` step. The headers' `static inline`
    /// functions run only inside such executables.
    fn coverC(ctx: *Ctx, name: []const u8, exe: *std.Build.Step.InstallArtifact, args: []const []const u8, ready: []const *std.Build.Step) void {
        const kcov = ctx.kcov orelse return;
        const b = ctx.b;
        const run = std.Build.Step.Run.create(b, b.fmt("cover {s}", .{name}));
        run.addFileArg(kcov);
        run.addArg("--skip-solibs");
        run.addArg("--include-pattern=/src/c/,/src/sdk/c/");
        const report = run.addOutputDirectoryArg(name);
        run.addArg(b.getInstallPath(.bin, exe.dest_sub_path));
        for (args) |a| run.addArg(a);
        run.step.dependOn(&exe.step);
        for (ready) |d| run.step.dependOn(d);
        ctx.coverage_reports.append(b.allocator, report) catch @panic("OOM");
    }

    /// Runs, under the root `test` step, the tests of `name`, a package of shared Zig modules that
    /// builds no library, and gives them to the `coverage` step unless its code is generated.
    fn moduleTests(ctx: *Ctx, name: []const u8, args: anytype, coverage: Coverage) void {
        const b = ctx.b;
        const kcov = if (coverage == .measured) ctx.kcov else null;
        const dependency = if (kcov) |path| b.dependency(name, withKcov(args, path)) else b.dependency(name, args);
        ctx.test_step.dependOn(&dependency.builder.top_level_steps.get("test").?.step);
        if (kcov != null) ctx.coverage_reports.append(b.allocator, dependency.namedLazyPath("coverage")) catch @panic("OOM");
    }

    /// Makes every C translation `compile` imports wait for the vcpkg ports and for `deps`, so a header
    /// a port or a fetch step provides exists before it is read. The translations are found through
    /// the module graph, since the build runner adds the steps a module graph implies only after
    /// `build` returns.
    fn orderTranslations(compile: *std.Build.Step.Compile, vcpkg_step: *std.Build.Step, deps: []const *std.Build.Step) void {
        for (compile.root_module.getGraph().modules) |mod| {
            const source = mod.root_source_file orelse continue;
            if (source != .generated) continue;
            const step = source.generated.file.step;
            if (step.id != .translate_c) continue;
            step.dependOn(vcpkg_step);
            for (deps) |d| step.dependOn(d);
        }
    }

    fn addCdeltaInputs(ctx: *Ctx, run: *std.Build.Step.Run, dir_path: []const u8) void {
        const b = ctx.b;
        var threaded: std.Io.Threaded = .init(b.allocator, .{});
        defer threaded.deinit();
        const io = threaded.io();
        var dir = std.Io.Dir.openDirAbsolute(io, dir_path, .{ .iterate = true }) catch return;
        defer dir.close(io);
        var walker = dir.walk(b.allocator) catch @panic("OOM");
        defer walker.deinit();
        while (walker.next(io) catch null) |entry| {
            if (entry.kind != .file) continue;
            if (std.mem.startsWith(u8, entry.path, "obj/") or std.mem.startsWith(u8, entry.path, "bin/")) continue;
            if (!std.mem.endsWith(u8, entry.basename, ".cs") and !std.mem.endsWith(u8, entry.basename, ".csproj")) continue;
            run.addFileInput(.{ .cwd_relative = b.pathJoin(&.{ dir_path, entry.path }) });
        }
    }

    fn cdelta(ctx: *Ctx, name: []const u8, project: []const u8) *std.Build.Step.Run {
        const b = ctx.b;
        const installed = b.getInstallPath(.bin, b.fmt("{s}{s}", .{ name, ctx.exe_suffix }));
        const output = if (std.fs.path.isAbsolute(installed)) installed else b.pathJoin(&.{ ctx.root, installed });
        const run = b.addSystemCommand(&.{
            "dotnet",
            "tool",
            "run",
            "cdc",
            "build",
            b.pathJoin(&.{ ctx.root, project }),
            "--toolchain",
            "zig",
            "-o",
            output,
        });
        run.setCwd(.{ .cwd_relative = b.pathJoin(&.{ ctx.root, "src/cdelta" }) });
        run.setEnvironmentVariable("CDELTA_ZIG", b.graph.zig_exe);
        run.setEnvironmentVariable("ZIG_LOCAL_CACHE_DIR", b.pathJoin(&.{ ctx.root, "build", "zig-cache" }));
        run.setEnvironmentVariable("ZIG_GLOBAL_CACHE_DIR", b.pathJoin(&.{ ctx.root, "build", "zig-global" }));
        run.setEnvironmentVariable("NUGET_HTTP_CACHE_PATH", b.pathJoin(&.{ ctx.root, "build", "nuget", "http-cache" }));
        run.setEnvironmentVariable("MSBUILDDISABLENODEREUSE", "1");
        run.expectExitCode(0);
        ctx.addCdeltaInputs(run, b.pathJoin(&.{ ctx.root, std.fs.path.dirname(project) orelse "." }));
        ctx.addCdeltaInputs(run, b.pathJoin(&.{ ctx.root, "src/cdelta/sdk" }));
        run.step.dependOn(ctx.cdelta_tool);
        run.step.dependOn(ctx.plugins_step);
        run.step.dependOn(ctx.vcpkg_step);
        return run;
    }

    fn example(ctx: *Ctx, demo_name: []const u8, args: anytype, deps: []const *std.Build.Step) *std.Build.Step.InstallArtifact {
        const b = ctx.b;
        const artifact = b.dependency(demo_name, args).artifact("demo");
        for (artifact.step.dependencies.items) |inner| {
            for (deps) |d| inner.dependOn(d);
        }
        for (deps) |d| artifact.step.dependOn(d);
        artifact.step.dependOn(ctx.vcpkg_step);
        return b.addInstallArtifact(artifact, .{
            .dest_dir = .{ .override = .{ .custom = "bin" } },
            .dest_sub_path = b.fmt("{s}{s}", .{ demo_name, ctx.exe_suffix }),
        });
    }
};

fn portsDigest(b: *std.Build, root: []const u8, parts: []const []const u8) [64]u8 {
    var threaded: std.Io.Threaded = .init(b.allocator, .{});
    defer threaded.deinit();
    const io = threaded.io();
    var hasher = std.crypto.hash.sha2.Sha256.init(.{});
    for (parts) |part| {
        hasher.update(part);
        hasher.update("\n");
    }
    const cwd = std.Io.Dir.cwd();
    for ([_][]const u8{ "vcpkg.json", "vcpkg-configuration.json" }) |name| {
        const contents = cwd.readFileAlloc(io, b.pathJoin(&.{ root, name }), b.allocator, .limited(1 << 20)) catch "";
        hasher.update(contents);
    }
    var names: std.ArrayList([]const u8) = .empty;
    const triplets_path = b.pathJoin(&.{ root, "vcpkg-triplets" });
    if (std.Io.Dir.openDirAbsolute(io, triplets_path, .{ .iterate = true })) |opened| {
        var dir = opened;
        defer dir.close(io);
        var it = dir.iterate();
        while (it.next(io) catch null) |entry| {
            if (entry.kind == .file) names.append(b.allocator, b.dupe(entry.name)) catch @panic("OOM");
        }
    } else |_| {}
    std.mem.sort([]const u8, names.items, {}, struct {
        fn lessThan(_: void, a: []const u8, c: []const u8) bool {
            return std.mem.lessThan(u8, a, c);
        }
    }.lessThan);
    for (names.items) |name| {
        hasher.update(name);
        const contents = cwd.readFileAlloc(io, b.pathJoin(&.{ triplets_path, name }), b.allocator, .limited(1 << 20)) catch "";
        hasher.update(contents);
    }
    var digest: [32]u8 = undefined;
    hasher.final(&digest);
    return std.fmt.bytesToHex(digest, .lower);
}

fn portsCurrent(b: *std.Build, stamp_path: []const u8, digest: [64]u8, lib_dir: []const u8) bool {
    var threaded: std.Io.Threaded = .init(b.allocator, .{});
    defer threaded.deinit();
    const io = threaded.io();
    const cwd = std.Io.Dir.cwd();
    const recorded = cwd.readFileAlloc(io, stamp_path, b.allocator, .limited(128)) catch return false;
    if (!std.mem.eql(u8, recorded, &digest)) return false;
    cwd.access(io, lib_dir, .{}) catch return false;
    return true;
}

const cdelta_release = "v0.1.0-rc.4";
const cdelta_packages = [_]struct { name: []const u8, sha256: []const u8 }{
    .{ .name = "CDelta.Cli.0.1.0-rc.4.nupkg", .sha256 = "49ef162e33eaa4ad97c17dfa60a261f2a3965ee2228e35ca46f00197cd6a2a02" },
    .{ .name = "CDelta.Sdk.0.1.0-rc.4.nupkg", .sha256 = "6308ad23d6171aff944304d25f61ff3163aef1c0d353d980e0c0d46f6486342f" },
};

/// Fetches the pinned packages of the CΔ release into the local feed `build/cdelta-feed`, which the
/// `nuget.config` files of the CΔ trees name, then restores the local tool `cdc` of `src/cdelta` from it.
fn cdeltaTool(b: *std.Build, root: []const u8) *std.Build.Step {
    const feed = b.addUpdateSourceFiles();
    for (cdelta_packages) |package| {
        const url = b.fmt("https://github.com/rael-g/c-delta/releases/download/{s}/{s}", .{ cdelta_release, package.name });
        feed.addCopyFileToSource(fetchFile(b, url, package.sha256, package.name), b.fmt("build/cdelta-feed/{s}", .{package.name}));
    }
    const restore = b.addSystemCommand(&.{ "dotnet", "tool", "restore" });
    restore.setCwd(.{ .cwd_relative = b.pathJoin(&.{ root, "src/cdelta" }) });
    restore.setEnvironmentVariable("NUGET_HTTP_CACHE_PATH", b.pathJoin(&.{ root, "build", "nuget", "http-cache" }));
    restore.expectExitCode(0);
    restore.step.dependOn(&feed.step);
    return &restore.step;
}

/// The file at `url`, downloaded by `scripts/fetch_file.zig` built for the host and kept only when
/// its SHA-256 is `sha256`; the run is cached on its arguments, so it downloads once.
fn fetchFile(b: *std.Build, url: []const u8, sha256: []const u8, basename: []const u8) std.Build.LazyPath {
    const exe = b.addExecutable(.{
        .name = "fetch_file",
        .root_module = b.createModule(.{ .root_source_file = b.path("scripts/fetch_file.zig"), .target = b.graph.host, .optimize = .ReleaseSafe }),
    });
    const run = b.addRunArtifact(exe);
    run.addArgs(&.{ url, sha256 });
    return run.addOutputFileArg(basename);
}

/// The name of the one struct the material file declares as `struct <Name> : IMaterial`; the build
/// stops when the file declares none or more than one, since the file name identifies the material.
fn materialStruct(path: []const u8, source: []const u8) []const u8 {
    var found: ?[]const u8 = null;
    var lines = std.mem.splitScalar(u8, source, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trimStart(u8, raw, " \t");
        if (!std.mem.startsWith(u8, line, "struct ")) continue;
        const rest = std.mem.trimStart(u8, line["struct ".len..], " \t");
        const name_end = std.mem.indexOfNone(u8, rest, "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_") orelse rest.len;
        const after = std.mem.trimStart(u8, rest[name_end..], " \t");
        if (name_end == 0 or after.len == 0 or after[0] != ':') continue;
        const base = std.mem.trimStart(u8, after[1..], " \t");
        if (!std.mem.startsWith(u8, base, "IMaterial")) continue;
        if (base.len > "IMaterial".len and (std.ascii.isAlphanumeric(base["IMaterial".len]) or base["IMaterial".len] == '_')) continue;
        if (found != null) std.debug.panic("{s}: more than one IMaterial struct; one material per file, so the file name identifies it", .{path});
        found = rest[0..name_end];
    }
    return found orelse std.debug.panic("{s}: no `struct <Name> : IMaterial`; an authored material must declare its IMaterial conformance", .{path});
}

/// The triplet `vcpkg-triplets/` holds for the platform of `t`, `<arch>-<os>-zig`, when there is
/// one; vcpkg's own `<arch>-<os>` otherwise.
fn defaultTriplet(b: *std.Build, root: []const u8, t: std.Target) []const u8 {
    const arch = switch (t.cpu.arch) {
        .x86_64 => "x64",
        .x86 => "x86",
        .aarch64 => "arm64",
        .arm => "arm",
        else => @tagName(t.cpu.arch),
    };
    const os = if (t.abi.isAndroid()) "android" else switch (t.os.tag) {
        .macos => "osx",
        else => @tagName(t.os.tag),
    };
    const standard = b.fmt("{s}-{s}", .{ arch, os });
    const ours = b.fmt("{s}-zig", .{standard});
    var threaded: std.Io.Threaded = .init(b.allocator, .{});
    defer threaded.deinit();
    std.Io.Dir.cwd().access(threaded.io(), b.pathJoin(&.{ root, "vcpkg-triplets", b.fmt("{s}.cmake", .{ours}) }), .{}) catch return standard;
    return ours;
}

/// The package of `linux` or `windows` when `t` is x86_64 on that system, the only ones the build
/// manifest carries; null for any other.
fn packageFor(t: std.Target, linux: []const u8, windows: []const u8) ?[]const u8 {
    if (t.cpu.arch != .x86_64) return null;
    return switch (t.os.tag) {
        .linux => linux,
        .windows => windows,
        else => null,
    };
}

fn hostName(b: *std.Build, t: std.Target) []const u8 {
    return b.fmt("{s}-{s}", .{ @tagName(t.cpu.arch), @tagName(t.os.tag) });
}

/// Creates each directory with its parents, for a tool that writes into one it does not create.
fn createDirs(b: *std.Build, dirs: []const []const u8) void {
    var threaded: std.Io.Threaded = .init(b.allocator, .{});
    defer threaded.deinit();
    const io = threaded.io();
    for (dirs) |dir| std.Io.Dir.cwd().createDirPath(io, dir) catch |err|
        std.debug.panic("cannot create {s}: {s}", .{ dir, @errorName(err) });
}

fn joinPaths(b: *std.Build, paths: []const []const u8) []const u8 {
    return std.mem.join(b.allocator, "|", paths) catch @panic("OOM");
}

/// Every plugin's own build.zig installs a shared library under Zig's default
/// per-target name — "name.dll" on Windows (no "lib" prefix), "libname.so"
/// elsewhere — so any consumer resolving one of these paths by hand (an
/// example's or test suite's `-Dlibs=`) needs to match that convention.
fn libFileName(b: *std.Build, target: std.Build.ResolvedTarget, name: []const u8) []const u8 {
    return if (target.result.os.tag == .windows)
        b.fmt("{s}.dll", .{name})
    else
        b.fmt("lib{s}.so", .{name});
}

/// The GTest suites are linked via a raw `-o <output>` system-compiler
/// invocation (tests/c/kernel/build.zig, tests/integration/cpp/build.zig),
/// not a Zig artifact — so unlike Zig's own addExecutable, nothing appends
/// ".exe" automatically. Without it, cmd.exe and PowerShell both refuse to
/// launch the file at all (only a POSIX-style exec layer like Git Bash's
/// tolerates the missing extension).
fn exeFileName(b: *std.Build, target: std.Build.ResolvedTarget, name: []const u8) []const u8 {
    return if (target.result.os.tag == .windows) b.fmt("{s}.exe", .{name}) else name;
}

fn withKcov(args: anytype, kcov: std.Build.LazyPath) WithKcov(@TypeOf(args)) {
    var merged: WithKcov(@TypeOf(args)) = undefined;
    inline for (@typeInfo(@TypeOf(args)).@"struct".fields) |field| @field(merged, field.name) = @field(args, field.name);
    merged.kcov = kcov;
    return merged;
}

fn WithKcov(comptime Args: type) type {
    const fields = @typeInfo(Args).@"struct".fields;
    var names: [fields.len + 1][]const u8 = undefined;
    var types: [fields.len + 1]type = undefined;
    for (fields, 0..) |field, i| {
        names[i] = field.name;
        types[i] = field.type;
    }
    names[fields.len] = "kcov";
    types[fields.len] = std.Build.LazyPath;
    return @Struct(.auto, null, &names, &types, &@splat(.{}));
}
