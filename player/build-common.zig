const std = @import("std");
const builtin = @import("builtin");

const auto_detect = @import("build-android-sdk.zig");

pub const ANDROID_TARGET_API_VERSION = "21";
pub const ANDROID_MIN_API_VERSION = "21";
pub const ANDROID_BUILD_TOOLS_VERSION = "34.0.0";
pub const ANDROID_NDK_VERSION = "28.2.13676358";

// TODO(jae): 2024-09-19 - Copy-pasted from https://github.com/ikskuh/ZigAndroidTemplate/blob/master/Sdk.zig
// Remove when https://github.com/ziglang/zig/issues/7935 is resolved.
pub fn applyAndroidX86TextRelocWorkaround(lib: *std.Build.Step.Compile) void {
    if (lib.root_module.resolved_target) |target2| {
        if (target2.result.cpu.arch == .x86) {
            const use_link_z_notext_workaround: bool = if (lib.bundle_compiler_rt) |bcr| bcr else false;
            if (use_link_z_notext_workaround) {
                // NOTE(jae): 2024-09-22
                // This workaround can prevent your libmain.so from loading. At least in my testing with running Android 10 (Q, API Level 29)
                //
                // This is due to:
                // "Text Relocations Enforced for API Level 23"
                // See: https://android.googlesource.com/platform/bionic/+/refs/tags/ndk-r14/android-changes-for-ndk-developers.md
                lib.link_z_notext = true;
            }
        }
    }
}

pub fn setAndroidLibC(b: *std.Build, target: std.Build.ResolvedTarget, step: *std.Build.Step.Compile, mod: *std.Build.Module) !void {
    const android_sdk = try auto_detect.findAndroidSDKConfig(b, &target.result, .{
        .api_version = ANDROID_TARGET_API_VERSION,
        .build_tools_version = ANDROID_BUILD_TOOLS_VERSION,
        .ndk_version = ANDROID_NDK_VERSION,
    });

    var libcData = std.Io.Writer.Allocating.init(b.allocator);
    const writer = &libcData.writer;
    (std.zig.LibCInstallation{
        .include_dir = android_sdk.android_ndk_include,
        .sys_include_dir = android_sdk.android_ndk_sysroot,
        .crt_dir = android_sdk.android_ndk_lib_host_arch_android,
    }).render(writer) catch unreachable;

    const libcFile = b.addWriteFiles().add("android-libc.txt", libcData.toOwnedSlice() catch unreachable);

    step.setLibCFile(libcFile);

    mod.addIncludePath(.{ .cwd_relative = android_sdk.android_ndk_include });
    mod.addIncludePath(.{ .cwd_relative = android_sdk.android_ndk_include_android });
    mod.addIncludePath(.{ .cwd_relative = android_sdk.android_ndk_include_host });
    mod.addIncludePath(.{ .cwd_relative = android_sdk.android_ndk_include_host_android });
    mod.addIncludePath(.{ .cwd_relative = android_sdk.android_ndk_include_host_arch_android });

    mod.addLibraryPath(.{ .cwd_relative = android_sdk.android_ndk_lib_host_arch_android });
}

pub fn addAndroidNdkIncludesToTranslateC(b: *std.Build, target: std.Build.ResolvedTarget, translate_c: *std.Build.Step.TranslateC) !void {
    const android_sdk = try auto_detect.findAndroidSDKConfig(b, &target.result, .{
        .api_version = ANDROID_TARGET_API_VERSION,
        .build_tools_version = ANDROID_BUILD_TOOLS_VERSION,
        .ndk_version = ANDROID_NDK_VERSION,
    });

    // `zig translate-c` chokes on the NDK's `T x[_Nonnull N]` /
    // `T x[_Nullable N]` array-parameter nullability syntax (real clang
    // handles it fine; it's specifically translate-c's AST importer that
    // rejects it as "nullability specifier cannot be applied to
    // non-pointer type"). Shadow the handful of NDK headers that use it
    // with a patched copy with the annotation stripped, and put that
    // directory ahead of the real NDK include paths so it's found first.
    const patched_ndk_headers = patchNdkNullabilityArrays(b, android_sdk.android_ndk_include_host) catch unreachable;
    translate_c.addIncludePath(patched_ndk_headers);

    translate_c.addIncludePath(.{ .cwd_relative = android_sdk.android_ndk_include });
    translate_c.addIncludePath(.{ .cwd_relative = android_sdk.android_ndk_include_android });
    translate_c.addIncludePath(.{ .cwd_relative = android_sdk.android_ndk_include_host });
    translate_c.addIncludePath(.{ .cwd_relative = android_sdk.android_ndk_include_host_android });
    translate_c.addIncludePath(.{ .cwd_relative = android_sdk.android_ndk_include_host_arch_android });
}

pub fn setDarwinSysroot(b: *std.Build, target: std.Build.ResolvedTarget, mod: *std.Build.Module) void {
    const sysroot = std.zig.system.darwin.getSdk(b.allocator, b.graph.io, &target.result);
    mod.addLibraryPath(.{ .cwd_relative = b.pathJoin(&.{ sysroot orelse "", "/usr/lib" }) });
    mod.addSystemIncludePath(.{ .cwd_relative = b.pathJoin(&.{ sysroot orelse "", "/usr/include" }) });
    mod.addFrameworkPath(.{ .cwd_relative = b.pathJoin(&.{ sysroot orelse "", "/System/Library/Frameworks" }) });
}

pub const LinkedLibraries = struct {
    ffmpeg: *std.Build.Step.Compile,
    mbedtls: *std.Build.Step.Compile,
};

pub fn addLibraries(b: *std.Build, target: std.Build.ResolvedTarget, optimize: std.builtin.OptimizeMode, mod: *std.Build.Module, maybe_step: ?*std.Build.Step.Compile) !LinkedLibraries {
    if (maybe_step) |step| {
        step.bundle_compiler_rt = true;
        step.bundle_ubsan_rt = true;
        step.linker_allow_shlib_undefined = true;
    }

    // FFmpeg

    const ffmpeg_libs = @import("build-ffmpeg.zig").buildFFmpeg(b, target, optimize);
    const ffmpeg_lib = ffmpeg_libs.ffmpeg;

    if (target.result.os.tag == .ios or target.result.os.tag == .macos) {
        setDarwinSysroot(b, target, ffmpeg_libs.ffmpeg.root_module);
        setDarwinSysroot(b, target, ffmpeg_libs.mbedtls.root_module);
    } else if (target.result.abi.isAndroid()) {
        try setAndroidLibC(b, target, ffmpeg_libs.ffmpeg, ffmpeg_libs.ffmpeg.root_module);
        try setAndroidLibC(b, target, ffmpeg_libs.mbedtls, ffmpeg_libs.mbedtls.root_module);

        mod.linkSystemLibrary("OpenSLES", .{});
        mod.linkSystemLibrary("android", .{});
        mod.linkSystemLibrary("log", .{});
    }

    mod.linkLibrary(ffmpeg_lib);

    // Miniaudio

    const miniaudio_c = b.dependency("miniaudio", .{}).path("extras/miniaudio_split/miniaudio.c");

    if (target.result.os.tag == .ios or target.result.os.tag == .macos) {
        mod.linkFramework("CoreFoundation", .{});
        mod.linkFramework("CoreAudio", .{});
        mod.linkFramework("AVFoundation", .{});
        mod.linkFramework("AudioToolbox", .{});

        mod.addCSourceFile(.{ .file = b.addWriteFiles().addCopyFile(miniaudio_c, "miniaudio.m"), .flags = &.{
            "-DMA_NO_DECODING",
            "-DMA_NO_ENCODING",
            "-DMA_NO_RUNTIME_LINKING",
            "-fwrapv",
        } });
    } else if (target.result.abi.isAndroid() and target.result.cpu.arch == .x86) {
        mod.addCSourceFile(.{
            .file = miniaudio_c,
            .flags = &.{
                "-DMA_NO_DECODING", "-DMA_NO_ENCODING", "-fwrapv", "-fPIC", "-DMA_NO_AAUDIO",
            },
        });
    } else if (target.result.abi.isAndroid() and target.result.cpu.arch == .arm) {
        mod.addCSourceFile(.{
            .file = miniaudio_c,
            .flags = &.{
                "-DMA_NO_DECODING",
                "-DMA_NO_ENCODING",
                "-fwrapv",
                "-mfloat-abi=softfp",
                "-DMA_NO_AAUDIO",
            },
        });
    } else {
        mod.addCSourceFile(.{
            .file = miniaudio_c,
            .flags = &.{
                "-DMA_NO_DECODING",
                "-DMA_NO_ENCODING",
                "-fwrapv",
                "-DMA_NO_AAUDIO",
            },
        });
    }

    const miniaudio_path = prepareMiniaudio(b);
    mod.addIncludePath(miniaudio_path.dirname());

    // C bindings (translate-c)

    const translate_c = b.addTranslateC(.{
        .root_source_file = b.path("src/c.h"),
        .target = target,
        .optimize = optimize,
    });

    translate_c.addIncludePath(ffmpeg_lib.getEmittedIncludeTree());
    translate_c.addIncludePath(miniaudio_path.dirname());

    if (target.result.os.tag == .ios or target.result.os.tag == .macos) {
        const sysroot = std.zig.system.darwin.getSdk(b.allocator, b.graph.io, &target.result);
        translate_c.addSystemIncludePath(.{ .cwd_relative = b.pathJoin(&.{ sysroot orelse "", "/usr/include" }) });
    } else if (target.result.abi.isAndroid()) {
        try addAndroidNdkIncludesToTranslateC(b, target, translate_c);
    }

    mod.addImport("c", translate_c.createModule());

    return .{ .ffmpeg = ffmpeg_lib, .mbedtls = ffmpeg_libs.mbedtls };
}

const ndk_headers_needing_nullability_patch = [_][]const u8{
    "stdlib.h",
    "unistd.h",
    "sys/socket.h",
    "sys/stat.h",
    "sys/time.h",
};

/// Returns a directory containing patched copies of the (few) NDK headers
/// that use the `T x[_Nonnull N]` / `T x[_Nullable N]` array-parameter
/// nullability syntax, with the annotation stripped, so `zig translate-c`
/// can parse them.
fn patchNdkNullabilityArrays(b: *std.Build, ndk_include_host: []const u8) !std.Build.LazyPath {
    const io = b.graph.io;
    const wf = b.addWriteFiles();

    for (ndk_headers_needing_nullability_patch) |rel_path| {
        const abs_path = b.pathJoin(&.{ ndk_include_host, rel_path });

        const original = try std.Io.Dir.cwd().readFileAlloc(io, abs_path, b.allocator, .unlimited);

        const step1 = try std.mem.replaceOwned(u8, b.allocator, original, "[_Nonnull ", "[");
        const patched = try std.mem.replaceOwned(u8, b.allocator, step1, "[_Nullable ", "[");

        _ = wf.add(rel_path, patched);
    }

    return wf.getDirectory();
}

fn prepareMiniaudio(b: *std.Build) std.Build.LazyPath {
    const miniaudio_h = b.dependency("miniaudio", .{}).path("extras/miniaudio_split/miniaudio.h");

    if (builtin.os.tag == .windows) {
        const tool_run = b.addSystemCommand(&.{"patch.exe"});
        tool_run.addFileArg(miniaudio_h);

        tool_run.addArg("-o");
        const ret = tool_run.addOutputFileArg("miniaudio.h");
        tool_run.addFileArg(b.path("src/miniaudio/zig_18247.patch"));
        b.getInstallStep().dependOn(&tool_run.step);
        return ret;
    }

    const tool_run = b.addSystemCommand(&.{"patch"});
    tool_run.addFileArg(miniaudio_h);

    tool_run.addArg("-o");
    const ret = tool_run.addOutputFileArg("miniaudio.h");
    tool_run.addFileArg(b.path("src/miniaudio/zig_18247.patch"));
    b.getInstallStep().dependOn(&tool_run.step);
    return ret;
}
