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

    player.mi_player_init();

    try w.bind(Webview, "player", playerCommand, w);

    g_webview = w;
    player.mi_player_register_event_callback(&onPlayerEvent);

    try w.run();

    player.mi_player_free();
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
