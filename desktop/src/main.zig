const builtin = @import("builtin");

const Webview = @import("webview").Webview;

const player = @import("player");

const std = @import("std");

pub fn main() !void {
    std.debug.print("", .{});

    const w = try Webview.create(builtin.mode == .debug, null);
    defer w.destroy() catch unreachable;
    try w.setTitle("Melodink");
    try w.setSize(800, 600, .none);

    try w.navigate("https://127.0.0.1:1234");

    const cache_directory = appCacheDirectory(std.heap.c_allocator);
    defer if (cache_directory) |dir| std.heap.c_allocator.free(dir);

    player.mi_player_init(if (cache_directory) |dir| dir.ptr else null);

    try w.bind(Webview, "player", playerCommand, w);

    g_webview = w;
    player.mi_player_register_event_callback(&onPlayerEvent);

    try w.run();

    player.mi_player_free();
}

fn getEnv(name: [:0]const u8) ?[]const u8 {
    const value = std.c.getenv(name.ptr) orelse return null;
    const slice = std.mem.span(value);
    return if (slice.len == 0) null else slice;
}

fn appCacheDirectory(allocator: std.mem.Allocator) ?[:0]u8 {
    const app_name = "melodink";
    const cache_name = "audio_caches";

    const result = switch (builtin.os.tag) {
        .linux => blk: {
            if (getEnv("XDG_CACHE_HOME")) |xdg| {
                if (std.fs.path.isAbsolute(xdg)) {
                    break :blk std.fmt.allocPrintSentinel(allocator, "{s}/{s}/{s}", .{ xdg, app_name, cache_name }, 0);
                }
            }
            const home = getEnv("HOME") orelse return null;
            break :blk std.fmt.allocPrintSentinel(allocator, "{s}/.cache/{s}/{s}", .{ home, app_name, cache_name }, 0);
        },
        .macos => blk: {
            const home = getEnv("HOME") orelse return null;
            break :blk std.fmt.allocPrintSentinel(allocator, "{s}/Library/Caches/{s}/{s}", .{ home, app_name, cache_name }, 0);
        },
        .windows => blk: {
            const local = getEnv("LOCALAPPDATA") orelse return null;
            break :blk std.fmt.allocPrintSentinel(allocator, "{s}\\{s}\\{s}", .{ local, app_name, cache_name }, 0);
        },
        else => return null,
    };

    return result catch null;
}

fn playerCommand(ctx: *Webview, id: [:0]const u8, req: [:0]const u8) void {
    const response = player.mi_player_command(req.ptr);
    if (response == null) {
        ctx.respond(id, .ok, "null") catch |err| {
            std.log.err("player command respond error: {}\n", .{err});
        };
        return;
    }
    defer player.mi_player_free_response(response);

    ctx.respond(id, .ok, std.mem.span(response)) catch |err| {
        std.log.err("player command respond error: {}\n", .{err});
    };
}

var g_webview: ?*Webview = null;

fn onPlayerEvent(json: [*c]const u8) callconv(.c) void {
    const w = g_webview orelse return;

    const js = std.fmt.allocPrintSentinel(
        std.heap.c_allocator,
        "window.dispatchEvent(new CustomEvent('player', {{ detail: {s} }}))",
        .{std.mem.span(json)},
        0,
    ) catch return;

    const boxed = std.heap.c_allocator.create([:0]const u8) catch {
        std.heap.c_allocator.free(js);
        return;
    };
    boxed.* = js;

    w.dispatch([:0]const u8, dispatchPlayerEvent, boxed) catch {
        std.heap.c_allocator.free(js);
        std.heap.c_allocator.destroy(boxed);
    };
}

fn dispatchPlayerEvent(js: *[:0]const u8, w: *Webview) void {
    defer std.heap.c_allocator.destroy(js);
    defer std.heap.c_allocator.free(js.*);

    w.eval(js.*) catch |err| {
        std.log.err("player event eval error: {}\n", .{err});
    };
}
