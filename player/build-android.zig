const std = @import("std");

const common = @import("build-common.zig");
const android_export = @import("build-android-export.zig");

pub fn build(b: *std.Build, optimize: std.builtin.OptimizeMode) !void {
    const aarch64 = try buildAndroidLibrary(
        b,
        b.resolveTargetQuery(.{
            .cpu_arch = .aarch64,
            .os_tag = .linux,
            .abi = .android,
        }),
        optimize,
    );

    installAndroid(b, .aarch64, aarch64);

    const arm = try buildAndroidLibrary(
        b,
        b.resolveTargetQuery(.{
            .cpu_arch = .arm,
            .os_tag = .linux,
            .abi = .android,
        }),
        optimize,
    );

    installAndroid(b, .arm, arm);

    const x86_64 = try buildAndroidLibrary(
        b,
        b.resolveTargetQuery(.{
            .cpu_arch = .x86_64,
            .os_tag = .linux,
            .abi = .android,
        }),
        optimize,
    );

    installAndroid(b, .x86_64, x86_64);

    const x86 = try buildAndroidLibrary(
        b,
        b.resolveTargetQuery(.{
            .cpu_arch = .x86,
            .os_tag = .linux,
            .abi = .android,
        }),
        optimize,
    );

    installAndroid(b, .x86, x86);
}

pub const AndroidArch = enum {
    aarch64,
    arm,
    x86_64,
    x86,
};

fn installAndroid(b: *std.Build, arch: AndroidArch, step: *std.Build.Step.Compile) void {
    const target_dir_name = switch (arch) {
        .aarch64 => "arm64-v8a",
        .arm => "armeabi-v7a",
        .x86_64 => "x86_64",
        .x86 => "x86",
    };

    const install = b.addInstallArtifact(step, .{ .dest_sub_path = b.fmt("../android/{s}/libmelodink_player.so", .{target_dir_name}) });

    b.getInstallStep().dependOn(&install.step);
}

fn buildAndroidLibrary(b: *std.Build, target: std.Build.ResolvedTarget, optimize: std.builtin.OptimizeMode) !*std.Build.Step.Compile {
    const player_root_mod = b.createModule(.{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
        .strip = optimize == .small,
    });

    player_root_mod.link_libc = true;

    const lib_mod = try android_export.createModule(b, target, optimize, player_root_mod);

    const lib = b.addLibrary(.{
        .linkage = .dynamic,
        .name = "melodink_player",
        .root_module = lib_mod,
    });

    // The NDK libc/include paths belong on `player_root_mod` (where the
    // actual C sources and `@import("c")` live), while the libc file itself
    // is a step-level (`lib`) setting.
    try common.setAndroidLibC(b, target, lib, player_root_mod);

    _ = try common.addLibraries(b, target, optimize, player_root_mod, lib);

    common.applyAndroidX86TextRelocWorkaround(lib);

    return lib;
}
