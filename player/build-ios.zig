const std = @import("std");

const common = @import("build-common.zig");

pub fn build(b: *std.Build, optimize: std.builtin.OptimizeMode) !void {
    const ios = try buildLibrary(
        b,
        b.resolveTargetQuery(.{
            .cpu_arch = .aarch64,
            .os_tag = .ios,
            .abi = null,
            .os_version_min = .{
                .semver = .{
                    .major = 12,
                    .minor = 0,
                    .patch = 0,
                },
            },
        }),
        optimize,
        .static,
    );

    const ios_sim = try buildLibrary(
        b,
        b.resolveTargetQuery(.{
            .cpu_arch = .aarch64,
            .os_tag = .ios,
            .abi = .simulator,
            .os_version_min = .{
                .semver = .{
                    .major = 12,
                    .minor = 0,
                    .patch = 0,
                },
            },

            // We force the Apple CPU model because the simulator
            // doesn't support the generic CPU model as of Zig 0.14 due
            // to missing "altnzcv" instructions, which is false. This
            // surely can't be right but we can fix this if/when we get
            // back to running simulator builds.
            .cpu_model = .{ .explicit = &std.Target.aarch64.cpu.apple_a17 },
        }),
        optimize,
        .static,
    );

    const xcframework = buildXCFramework(b, &.{
        .{
            .library = ios,
            .headers = b.path("include"),
        },
        .{
            .library = ios_sim,
            .headers = b.path("include"),
        },
    }, "MelodinkPlayer.xcframework");

    b.installDirectory(.{
        .source_dir = xcframework,
        .install_dir = .prefix,
        .install_subdir = "ios/MelodinkPlayer.xcframework",
    });
}

const Library = struct {
    library: std.Build.LazyPath,

    headers: std.Build.LazyPath,
};

fn buildXCFramework(b: *std.Build, libraries: []const Library, name: []const u8) std.Build.LazyPath {
    const tool_run = b.addSystemCommand(&.{ "xcodebuild", "-create-xcframework" });

    for (libraries) |lib| {
        tool_run.addArg("-library");
        tool_run.addFileArg(lib.library);
        tool_run.addArg("-headers");
        tool_run.addDirectoryArg(lib.headers);
    }

    tool_run.addArg("-output");

    const ret = tool_run.addOutputDirectoryArg(name);
    b.getInstallStep().dependOn(&tool_run.step);
    return ret;
}

fn buildLibrary(b: *std.Build, target: std.Build.ResolvedTarget, optimize: std.builtin.OptimizeMode, linkage: std.builtin.LinkMode) !std.Build.LazyPath {
    const lib_mod = b.createModule(.{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
        .strip = optimize == .small,
    });

    const lib = b.addLibrary(.{
        .linkage = linkage,
        .name = "melodink_player",
        .root_module = lib_mod,
    });

    common.setDarwinSysroot(b, target, lib.root_module);

    const linked = try common.addLibraries(b, target, optimize, lib.root_module, lib);

    return mergeStaticLibraries(b, "libmelodink_player.a", &.{ lib, linked.ffmpeg, linked.mbedtls });
}

fn mergeStaticLibraries(b: *std.Build, name: []const u8, libs: []const *std.Build.Step.Compile) std.Build.LazyPath {
    const tool_run = b.addSystemCommand(&.{ "xcrun", "libtool", "-static", "-o" });
    const output = tool_run.addOutputFileArg(name);
    for (libs) |lib| {
        tool_run.addFileArg(lib.getEmittedBin());
    }
    return output;
}
