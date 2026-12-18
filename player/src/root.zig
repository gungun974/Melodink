const std = @import("std");
const builtin = @import("builtin");

const c = @import("c");
const cc = @import("c.zig");

const PlayerMod = @import("player.zig");
const TrackMod = @import("track.zig");
const Player = PlayerMod.Player;

pub const debug = if (builtin.target.os.tag == .ios) struct {
    pub const SelfInfo = void;
} else struct {};

var player: ?Player = null;
var gpa: std.heap.DebugAllocator(.{}) = undefined;
var allocator: std.mem.Allocator = undefined;
var threaded: std.Io.Threaded = undefined;
var io: std.Io = undefined;

pub export fn mi_player_init(cache_directory: [*c]const u8) void {
    if (player != null) {
        return;
    }

    c.av_log_set_level(c.AV_LOG_QUIET);

    gpa = std.heap.DebugAllocator(.{}).init;

    allocator = gpa.allocator();

    threaded = std.Io.Threaded.init(allocator, .{ .async_limit = .limited(8) });
    io = threaded.io();

    var internal_cache_directory: ?[]const u8 = null;

    if (cache_directory != null) {
        internal_cache_directory = cache_directory[0..std.mem.len(cache_directory)];
    }

    player = Player.new(allocator, io, internal_cache_directory) catch |err| {
        std.log.warn("Failed to init MelodinkPlayer : {}", .{err});
        threaded.deinit();
        _ = gpa.deinit();
        return;
    };

    player.?.startInternalThread() catch |err| {
        std.log.warn("Failed to start MelodinkPlayer internal thread : {}", .{err});
        mi_player_free();
        return;
    };
}

const CommandName = enum {
    play,
    pause,
    seek,
    set_loop,
    set_quality,
    set_volume,
    skip_to_previous,
    skip_to_next,
    set_audios,
    get_state,
};

const Command = struct {
    command: CommandName,
    position: f64 = 0,
    loop: bool = false,
    quality: TrackMod.TrackQuality = .lossless,
    volume: f64 = 1.0,
    server_url: []const u8 = "",
    media_token: []const u8 = "",
    previous: ?PlayerMod.MelodinkTrackRequest = null,
    current: ?PlayerMod.MelodinkTrackRequest = null,
    nexts: []const PlayerMod.MelodinkTrackRequest = &.{},
};

pub export fn mi_player_command(req: [*c]const u8) [*c]const u8 {
    const parsed = std.json.parseFromSlice([]const Command, allocator, std.mem.span(req), .{ .ignore_unknown_fields = true }) catch |err| {
        const response = std.fmt.allocPrintSentinel(allocator, "{{\"error\":\"invalid command: {s}\"}}", .{@errorName(err)}, 0) catch return null;
        return response.ptr;
    };
    defer parsed.deinit();

    var failure: ?anyerror = null;
    var state_response: ?[:0]u8 = null;

    if (parsed.value.len == 0 or player == null) {
        failure = error.NoCommandOrPlayer;
    } else {
        const command = parsed.value[0];

        switch (command.command) {
            .play => player.?.play() catch |err| {
                failure = err;
            },
            .pause => player.?.pause() catch |err| {
                failure = err;
            },
            .seek => player.?.seek(command.position) catch |err| {
                failure = err;
            },
            .set_loop => player.?.setLoopMode(if (command.loop) .one else .none),
            .set_quality => player.?.setQuality(command.quality) catch |err| {
                failure = err;
            },
            .set_volume => player.?.setVolume(command.volume),
            .skip_to_previous => player.?.skipToPrevious(),
            .skip_to_next => player.?.skipToNext(),
            .get_state => {
                player.?.track_manager.current_track_mutex.lock(io) catch unreachable;
                defer player.?.track_manager.current_track_mutex.unlock(io);

                state_response = player.?.stateJson(if (player.?.track_manager.current_track) |track| track.getStatus() else .idle) catch |err| blk: {
                    failure = err;
                    break :blk null;
                };
            },
            .set_audios => player.?.setAudios(command.server_url, command.media_token, command.previous, command.current, command.nexts) catch |err| {
                failure = err;
            },
        }
    }

    if (failure) |err| {
        std.log.warn("Player command failed : {}", .{err});

        const response = std.fmt.allocPrintSentinel(allocator, "{{\"error\":\"{s}\"}}", .{@errorName(err)}, 0) catch return null;
        return response.ptr;
    }

    if (state_response) |json| {
        return json.ptr;
    }

    const response = allocator.dupeSentinel(u8, "{\"ok\":true}", 0) catch return null;

    return response.ptr;
}

pub export fn mi_player_free_response(str: [*c]const u8) void {
    if (str == null) {
        return;
    }

    allocator.free(std.mem.span(str));
}

pub export fn mi_player_free() void {
    if (player == null) {
        return;
    }

    defer _ = gpa.deinit();
    defer threaded.deinit();

    player.?.free();

    player = null;
}
pub export fn mi_player_register_event_callback(callback: cc.EventCallback) void {
    player.?.send_event = callback;
}

test "tests" {
    _ = @import("player.zig");
}
