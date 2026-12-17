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

pub export fn mi_player_init() void {
    if (player != null) {
        return;
    }

    c.av_log_set_level(c.AV_LOG_QUIET);

    gpa = std.heap.DebugAllocator(.{}).init;

    allocator = gpa.allocator();

    threaded = std.Io.Threaded.init(allocator, .{ .async_limit = .limited(8) });
    io = threaded.io();

    player = Player.new(allocator, io) catch |err| {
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
    cache_directory: ?[]const u8 = null,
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
            .set_audios => player.?.setAudios(command.server_url, command.media_token, command.cache_directory, command.previous, command.current, command.nexts) catch |err| {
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
//
// pub export fn mi_player_play() void {
//     player.?.play() catch |err| {
//         std.log.warn("Unable to play : {}", .{err});
//     };
// }
//
// pub export fn mi_player_pause() void {
//     player.?.pause() catch |err| {
//         std.log.warn("Unable to pause : {}", .{err});
//     };
// }
//
// pub export fn mi_player_seek(position: f64) void {
//     player.?.seek(position) catch |err| {
//         std.log.warn("Unable to seek : {}", .{err});
//     };
// }
//
// pub export fn mi_player_skip_to_previous() void {
//     player.?.skipToPrevious();
// }
//
// pub export fn mi_player_skip_to_next() void {
//     player.?.skipToNext();
// }
//
// pub const ExternalMelodinkTrackRequest = extern struct {
//     serverURL: [*c]const u8,
//     cachePath: [*c]const u8,
//     trackId: u64,
//     originalAudioHash: [*c]const u8,
//     downloadedPath: [*c]const u8,
// };
//
// pub export fn mi_player_set_audios(virtual_index: usize, play_request_index: usize, requests: [*c]const ExternalMelodinkTrackRequest, request_count: usize, server_auth: [*c]const u8) void {
//     loadCMelodinkRequest(virtual_index, play_request_index, requests, request_count, server_auth) catch |err| {
//         std.log.warn("Unable to set audios : {}", .{err});
//     };
// }
//
// pub fn loadCMelodinkRequest(virtual_index: usize, play_request_index: usize, requests: [*c]const ExternalMelodinkTrackRequest, request_count: usize, server_auth: [*c]const u8) !void {
//     const melodink_requests = try allocator.alloc(PlayerMod.MelodinkTrackRequest, request_count);
//     defer allocator.free(melodink_requests);
//
//     for (0..request_count) |i| {
//         const request = requests[i];
//
//         melodink_requests[i] = .{
//             .id = @intCast(request.trackId),
//             .server_url = request.serverURL[0..std.mem.len(request.serverURL)],
//             .downloaded_path = if (request.downloadedPath != null) request.downloadedPath[0..std.mem.len(request.downloadedPath)] else null,
//             .original_audio_hash = if (request.originalAudioHash != null) request.originalAudioHash[0..std.mem.len(request.originalAudioHash)] else null,
//             .cache_path = if (request.cachePath != null) request.cachePath[0..std.mem.len(request.cachePath)] else null,
//         };
//     }
//
//     try player.?.setAudios(virtual_index, play_request_index, melodink_requests, server_auth[0..std.mem.len(server_auth)]);
// }
//
// pub export fn mi_player_set_equalizer(enable: bool, bands: usize, frequencies: [*c]const f64, gains: [*c]const f64) void {
//     player.?.setEqualizer(enable, frequencies[0..bands], gains[0..bands]) catch |err| {
//         std.log.warn("Unable to set equalizer : {}", .{err});
//     };
// }
//
// pub export fn mi_player_set_loop_mode(loop: u8) void {
//     player.?.setLoopMode(@enumFromInt(loop));
// }
//
// pub export fn mi_player_set_quality(quality: u8) void {
//     player.?.setQuality(@enumFromInt(quality)) catch |err| {
//         std.log.warn("Unable to change quality : {}", .{err});
//     };
// }
//
// pub export fn mi_player_get_current_playing() bool {
//     return player.?.getIsPlaying();
// }
//
// pub export fn mi_player_get_current_track_pos() u64 {
//     return player.?.getCurrentVirtualTrack();
// }
//
// pub export fn mi_player_get_current_position() f64 {
//     return player.?.getCurrentPosition();
// }
//
// pub export fn mi_player_get_current_buffered_position() f64 {
//     return player.?.getBufferedPosition();
// }
//
// pub export fn mi_player_get_current_player_state() u8 {
//     return @intFromEnum(player.?.getCurrentState());
// }
//
// pub export fn mi_player_get_current_loop_mode() u8 {
//     return @intFromEnum(player.?.getLoopMode());
// }
//
// pub export fn mi_player_set_volume(volume: f64) void {
//     player.?.setVolume(volume);
// }
//
// pub export fn mi_player_get_volume() f64 {
//     return player.?.getVolume();
// }
//
// pub const ExternalDebugTrackArray = extern struct {
//     len: usize,
//     ptr: [*c]const PlayerMod.DebugTrack,
// };
//
// pub export fn mi_player_get_debug_tracks() ExternalDebugTrackArray {
//     const debug_tracks = player.?.getDebugTracks();
//
//     return .{
//         .len = debug_tracks.len,
//         .ptr = debug_tracks.ptr,
//     };
// }

test "tests" {
    _ = @import("player.zig");
}
