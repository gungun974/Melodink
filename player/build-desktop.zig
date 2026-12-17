const std = @import("std");

const common = @import("build-common.zig");

/// Plain 'player' module, consumable directly by another Zig package (e.g.
/// the desktop app) via `b.dependency("player", ...).module("player")`,
/// with no separate .so/.a produced for that consumer. Also expose it
/// packaged as a dynamic library, for standalone build/check/test purposes.
/// Covers Linux, macOS, and Windows.
pub fn build(b: *std.Build, target: std.Build.ResolvedTarget, optimize: std.builtin.OptimizeMode) void {
    const player_mod = b.addModule("player", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
        .strip = optimize == .small,
    });

    player_mod.link_libc = true;

    if (target.result.os.tag == .macos) {
        common.setDarwinSysroot(b, target, player_mod);
    }

    _ = common.addLibraries(b, target, optimize, player_mod, null) catch unreachable;

    const lib = b.addLibrary(.{
        .linkage = .dynamic,
        .name = "melodink_player",
        .root_module = player_mod,
    });

    b.installArtifact(lib);

    const lib_check = b.addObject(.{
        .name = "MelodinkZigPlayer",
        .root_module = lib.root_module,
    });

    lib_check.root_module.addIncludePath(b.dependency("miniaudio", .{}).path("extras/miniaudio_split/miniaudio.h"));

    // Test

    const exe_unit_tests = b.addTest(.{
        .root_module = lib.root_module,
    });

    const run_exe_unit_tests = b.addRunArtifact(exe_unit_tests);

    const check = b.step("check", "Check if MelodinkZigPlayer compiles");
    check.dependOn(&lib_check.step);

    const test_step = b.step("test", "Run unit tests");
    test_step.dependOn(&run_exe_unit_tests.step);
}
