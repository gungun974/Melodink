const std = @import("std");

const build_android = @import("build-android.zig");
const build_ios = @import("build-ios.zig");
const build_desktop = @import("build-desktop.zig");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});

    const optimize = b.standardOptimizeOption(.{});

    if (target.result.os.tag == .ios) {
        build_ios.build(b, optimize) catch unreachable;
        return;
    }

    if (target.result.abi.isAndroid()) {
        build_android.build(b, optimize) catch unreachable;
        return;
    }

    build_desktop.build(b, target, optimize);
}
