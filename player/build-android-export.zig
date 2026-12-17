const std = @import("std");

const common = @import("build-common.zig");

pub fn createModule(
    b: *std.Build,
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.OptimizeMode,
    player_root_mod: *std.Build.Module,
) !*std.Build.Module {
    const translate_c = b.addTranslateC(.{
        .root_source_file = b.path("src/jni.h"),
        .target = target,
        .optimize = optimize,
    });
    try common.addAndroidNdkIncludesToTranslateC(b, target, translate_c);

    const mod = b.createModule(.{
        .root_source_file = b.path("src/jni.zig"),
        .target = target,
        .optimize = optimize,
        .strip = optimize == .small,
    });

    mod.link_libc = true;
    mod.addImport("player_root", player_root_mod);
    mod.addImport("jni", translate_c.createModule());

    return mod;
}
