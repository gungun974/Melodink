const std = @import("std");

const Thread = std.Thread;

const c = @import("c");
const cc = @import("c.zig");

const TrackMod = @import("track.zig");

const Equalizer = @import("equalizer.zig");
const ThreadPool = @import("thread_pool.zig");

const Track = TrackMod.Track;
const TrackQuality = TrackMod.TrackQuality;
const TrackStatus = TrackMod.TrackStatus;

const DebugTrackFormat = enum(u8) {
    u8,
    s16,
    s32,
    flt,
};

pub const DebugTrack = extern struct {
    id: [*c]const u8,
    id_len: usize,
    quality: TrackQuality,
    current_track: bool,
    status: TrackStatus,
    current_playback: f64,
    buffered_playback: f64,
    cache_hit_ratio: f64,
    sample_format: DebugTrackFormat,
    sample_size: u8,
    sample_rate: u64,
    channel_count: u64,
};

const TrackManager = struct {
    const Self = @This();

    const TrackArrayList = std.ArrayList(*Track);
    const TrackStringHashMap = std.StringHashMap(*Track);

    const CacheAVIO = @import("cache.zig");

    current_track_mutex: std.Io.Mutex = .init,

    allocator: std.mem.Allocator,
    io: std.Io,

    manage_loaded_tracks: TrackStringHashMap,

    previous_track: ?*Track = null,
    current_track: ?*Track = null,
    next_tracks: TrackArrayList,

    protected_opened_cache_paths: CacheAVIO.ProtectedOpenedPathsList,

    cache_directory: ?[]const u8,

    pub fn init(allocator: std.mem.Allocator, io: std.Io, cache_directory: ?[]const u8) !Self {
        var internal_cache_directory: ?[]u8 = null;

        if (cache_directory != null) {
            internal_cache_directory = try allocator.alloc(u8, cache_directory.?.len);
            std.mem.copyBackwards(u8, internal_cache_directory.?, cache_directory.?);
        }
        errdefer if (cache_directory != null) allocator.free(cache_directory.?);

        return .{
            .allocator = allocator,
            .io = io,

            .manage_loaded_tracks = TrackStringHashMap.init(allocator),
            .next_tracks = .empty,

            .protected_opened_cache_paths = CacheAVIO.ProtectedOpenedPathsList.init(allocator, io),

            .cache_directory = cache_directory,
        };
    }

    pub fn deinit(self: *Self) void {
        var iterator = self.manage_loaded_tracks.iterator();

        while (iterator.next()) |track| {
            track.value_ptr.*.free();
        }

        self.next_tracks.deinit(self.allocator);
        self.manage_loaded_tracks.deinit();

        self.protected_opened_cache_paths.deinit();

        if (self.cache_directory != null) {
            self.allocator.free(self.cache_directory.?);
        }
    }

    fn freeTrack(self: *Self, track: *Track) void {
        track.waitThreadHandlerIsStop();
        track.*.free();
        self.allocator.destroy(track);
    }

    fn compareStrings(a: ?[]const u8, b: ?[]const u8) bool {
        if (a == null and b == null) return true;
        if (a == null or b == null) return false;
        return std.mem.eql(u8, a.?, b.?);
    }

    pub fn loads(self: *Self, server_url: []const u8, media_token: []const u8, previous_request: ?MelodinkTrackRequest, current_request: ?MelodinkTrackRequest, next_requests: []const MelodinkTrackRequest, quality: TrackQuality, pool: *ThreadPool) !void {
        var requests: std.ArrayList(MelodinkTrackRequest) = .empty;
        defer requests.deinit(self.allocator);

        if (previous_request != null) {
            try requests.append(self.allocator, previous_request.?);
        }
        if (current_request != null) {
            try requests.append(self.allocator, current_request.?);
        }
        try requests.appendSlice(self.allocator, next_requests);

        // unload old tracks
        var iterator = self.manage_loaded_tracks.iterator();
        var tracksToRemove: std.ArrayList(*Track) = .empty;
        defer tracksToRemove.deinit(self.allocator);

        while (iterator.next()) |track| {
            var keep = false;
            for (requests.items) |request| {
                if (!std.mem.eql(u8, track.value_ptr.*.id, request.id)) {
                    continue;
                }

                if (!compareStrings(request.audio_hash, track.value_ptr.*.audio_hash)) {
                    break;
                }

                keep = true;
                break;
            }

            if (!keep) {
                try tracksToRemove.append(self.allocator, track.value_ptr.*);
            }
        }

        for (tracksToRemove.items) |trackToRemove| {
            if (self.current_track == trackToRemove) {
                self.current_track_mutex.lock(self.io) catch unreachable;
                self.current_track = null;
                self.current_track_mutex.unlock(self.io);
            }

            _ = self.manage_loaded_tracks.remove(trackToRemove.id);

            pool.spawn(self.io, TrackManager.freeTrack, .{ self, trackToRemove });
        }

        // load new tracks
        for (requests.items) |request| {
            if (!self.manage_loaded_tracks.contains(request.id)) {
                const new_track = try self.allocator.create(Track);
                errdefer self.allocator.destroy(new_track);

                new_track.* = try Track.new(self.allocator, self.io, request.id, quality, server_url, null, request.audio_hash, self.cache_directory, media_token, &self.protected_opened_cache_paths);

                try self.manage_loaded_tracks.put(new_track.id, new_track);
            }
        }

        // set every order

        self.current_track_mutex.lock(self.io) catch unreachable;
        if (current_request != null) {
            self.current_track = self.manage_loaded_tracks.getPtr(current_request.?.id).?.*;
        } else {
            self.current_track = null;
        }
        self.current_track_mutex.unlock(self.io);

        if (previous_request != null) {
            self.previous_track = self.manage_loaded_tracks.getPtr(previous_request.?.id).?.*;
        } else {
            self.previous_track = null;
        }

        try self.next_tracks.resize(self.allocator, next_requests.len);

        for (0..next_requests.len) |i| {
            const request = next_requests[next_requests.len - 1 - i];

            self.next_tracks.items[i] = self.manage_loaded_tracks.getPtr(request.id).?.*;
        }

        // every other tracks should have a playback ready from start

        var iterator2 = self.manage_loaded_tracks.iterator();

        while (iterator2.next()) |track| {
            if (current_request != null and std.mem.eql(u8, track.value_ptr.*.id, current_request.?.id)) {
                continue;
            }

            track.value_ptr.*.need_reset = true;
        }
    }

    pub fn swapTracksQuality(self: *Self, quality: TrackQuality, perform_hot_swap: bool, pool: *ThreadPool) !void {
        const current_track = self.current_track;

        var iterator = self.manage_loaded_tracks.iterator();

        while (iterator.next()) |entry| {
            const track = entry.value_ptr.*;

            if (track.downloaded_path != null) {
                continue;
            }

            if (track.quality == quality) {
                continue;
            }

            if (current_track != null and current_track.? == track) {
                if (!perform_hot_swap) {
                    return;
                }
                const current_position = track.getCurrentPlaybackTime();
                track.close();
                track.quality = quality;
                try track.open(pool);
                track.seekWhenReady(current_position, true);
            } else {
                track.close();
                track.quality = quality;
                try track.open(pool);
            }
        }
    }
};

pub const LoopMode = enum(u8) {
    none,
    one,
    all,
};

pub const MelodinkTrackRequest = struct {
    id: []const u8,
    // downloaded_path: ?[]const u8 = null,
    audio_hash: ?[]const u8 = null,
};

pub const Player = struct {
    const Self = @This();

    internal_process_thread: ?Thread = null,

    tracks_mutex: std.Io.Mutex = .init,
    ma_device_mutex: std.Io.Mutex = .init,

    target_quality: TrackQuality,
    current_quality: TrackQuality,

    track_manager: *TrackManager,

    paused: bool = true,
    audio_volume: f64 = 1.0,

    loop_mode: LoopMode = .none,

    ma_context: *c.ma_context = undefined,
    ma_device: *c.ma_device = undefined,
    ma_device_config: c.ma_device_config,
    has_init_ma_device: bool = false,

    equalizer: *Equalizer = undefined,

    allocator: std.mem.Allocator,
    io: std.Io,

    send_event: ?cc.EventCallback = null,

    last_sendend_event_update_state: ?TrackStatus = null,

    pool_threads: *ThreadPool = undefined,

    debug_tracks: std.ArrayListUnmanaged(DebugTrack) = .empty,

    fn sendEvent(self: *Self, comptime fmt: []const u8, args: anytype) void {
        const json = std.fmt.allocPrintSentinel(self.allocator, fmt, args, 0) catch unreachable; //TODO: handle failure
        defer self.allocator.free(json);

        self.send_event.?.?(json.ptr);
    }

    fn sendEventAudioChanged(self: *Self) void {
        if (self.send_event == null) {
            return;
        }
        self.sendEvent("{{\"event\":\"audioChanged\"}}", .{});

        self.sendEventUpdateState(if (self.track_manager.current_track) |track| track.getStatus() else .idle, true);
    }

    pub fn stateJson(self: *Self, status: TrackStatus) ![:0]u8 {
        var position: f64 = 0;
        var buffered_position: f64 = 0;

        if (self.track_manager.current_track) |track| {
            position = track.getCurrentPlaybackTime();
            buffered_position = track.getBufferedPlaybackTime();
        }

        return std.fmt.allocPrintSentinel(
            self.allocator,
            "{{\"status\":{},\"playing\":{},\"position\":{d},\"buffered_position\":{d},\"loop\":{},\"volume\":{d}}}",
            .{ @backingInt(status), !self.paused and status != .completed, position, buffered_position, self.loop_mode == .one, self.audio_volume },
            0,
        );
    }

    fn sendEventUpdateState(self: *Self, value: TrackStatus, force: bool) void {
        if (self.send_event == null) {
            return;
        }
        if (!force and self.last_sendend_event_update_state != null and self.last_sendend_event_update_state.? == value) {
            return;
        }
        const state_json = self.stateJson(value) catch return;
        defer self.allocator.free(state_json);

        self.sendEvent("{{\"event\":\"updateState\",\"state\":{s}}}", .{state_json});
        self.last_sendend_event_update_state = value;
    }

    pub fn sendEventTest(self: *Self) void {
        if (self.send_event == null) {
            return;
        }
        self.sendEvent("{{\"event\":\"test\",\"message\":\"hoi\"}}", .{});
    }

    pub fn new(allocator: std.mem.Allocator, io: std.Io, cache_directory: ?[]const u8) !Self {
        const track_manager = try allocator.create(TrackManager);
        errdefer allocator.destroy(track_manager);

        track_manager.* = try TrackManager.init(allocator, io, cache_directory);

        const pool = try allocator.create(ThreadPool);
        errdefer allocator.destroy(pool);

        pool.* = .{};

        const ma_context = try allocator.create(c.ma_context);
        errdefer allocator.destroy(ma_context);

        var context_config = c.ma_context_config_init();

        context_config.coreaudio.noAudioSessionActivate = c.MA_FALSE;
        context_config.coreaudio.noAudioSessionDeactivate = c.MA_FALSE;
        context_config.coreaudio.sessionCategory = c.ma_ios_session_category_playback;

        if (c.ma_context_init(null, 0, &context_config, ma_context) != c.MA_SUCCESS) {
            return error.CantInitMiniaudioContext;
        }

        const equalizer = try allocator.create(Equalizer);
        errdefer allocator.destroy(equalizer);

        equalizer.* = Equalizer{
            .allocator = allocator,
            .io = io,
        };

        return .{
            .allocator = allocator,
            .io = io,

            .track_manager = track_manager,

            .target_quality = TrackQuality.lossless,
            .current_quality = TrackQuality.lossless,

            .ma_context = ma_context,
            .ma_device = try allocator.create(c.ma_device),
            .ma_device_config = c.ma_device_config_init(c.ma_device_type_playback),

            .equalizer = equalizer,

            .pool_threads = pool,
        };
    }

    pub fn startInternalThread(self: *Self) !void {
        if (self.internal_process_thread != null) {
            return;
        }
        self.internal_process_thread = try Thread.spawn(.{}, Self.internalThreadTicker, .{self});
    }

    fn internalThreadTicker(self: *Self) void {
        while (true) {
            self.process() catch |err| {
                std.log.err("Error in the internal processing thread {}", .{err});
            };
            self.io.sleep(.fromNanoseconds(std.time.ns_per_ms), .awake) catch {};
        }
    }

    pub fn stopInternalThread(self: *Self) void {
        if (self.internal_process_thread == null) {
            return;
        }
        self.internal_process_thread.?.join();
        self.internal_process_thread = null;
    }

    pub fn free(self: *Self) void {
        self.stopInternalThread();

        if (self.has_init_ma_device) {
            c.ma_device_uninit(self.ma_device);
            self.equalizer.deinit();
            self.has_init_ma_device = false;
        }

        self.pool_threads.deinit(self.io);

        self.allocator.destroy(self.pool_threads);

        self.track_manager.deinit();

        self.allocator.destroy(self.track_manager);

        self.allocator.destroy(self.ma_device);

        _ = c.ma_context_uninit(self.ma_context);

        self.allocator.destroy(self.ma_context);

        self.equalizer.free();

        self.allocator.destroy(self.equalizer);

        self.debug_tracks.clearAndFree(self.allocator);
    }

    pub fn play(self: *Self) !void {
        self.ma_device_mutex.lock(self.io) catch unreachable;
        defer self.ma_device_mutex.unlock(self.io);

        if (!self.paused) {
            return;
        }

        self.paused = false;

        self.sendEventUpdateState(if (self.track_manager.current_track) |track| track.getStatus() else .idle, true);

        if (!self.has_init_ma_device) {
            return;
        }

        errdefer self.paused = false;

        try self.device_start();
    }

    fn device_start(self: *Self) !void {
        if (!self.has_init_ma_device) {
            return;
        }

        if (c.ma_device_start(self.ma_device) == c.MA_SUCCESS) {
            return;
        }

        self.io.sleep(.fromNanoseconds(std.time.ns_per_ms * 5), .awake) catch {};

        const current_track = self.track_manager.current_track;

        if (current_track == null) {
            return error.CantStartMiniaudio;
        }

        c.ma_device_uninit(self.ma_device);
        self.equalizer.deinit();
        self.has_init_ma_device = false;

        const track = current_track.?;

        try self.equalizer.init(track.getAudioChannelCount(), track.getAudioSampleRate());

        if (c.ma_device_init(self.ma_context, &self.ma_device_config, self.ma_device) !=
            c.MA_SUCCESS)
        {
            return error.CantStartMiniaudio;
        }

        self.has_init_ma_device = true;

        self.io.sleep(.fromNanoseconds(std.time.ns_per_ms * 5), .awake) catch {};

        if (c.ma_device_start(self.ma_device) != c.MA_SUCCESS) {
            return error.CantStartMiniaudio;
        }
    }

    pub fn pause(self: *Self) !void {
        self.ma_device_mutex.lock(self.io) catch unreachable;
        defer self.ma_device_mutex.unlock(self.io);

        if (self.paused) {
            return;
        }

        self.paused = true;

        self.sendEventUpdateState(if (self.track_manager.current_track) |track| track.getStatus() else .idle, true);

        if (!self.has_init_ma_device) {
            return;
        }

        if (c.ma_device_stop(self.ma_device) != c.MA_SUCCESS) {
            self.paused = false;
            return error.CantStopMiniaudio;
        }
    }

    pub fn seek(self: *Self, new_time: f64) !void {
        self.ma_device_mutex.lock(self.io) catch unreachable;
        defer self.ma_device_mutex.unlock(self.io);

        self.tracks_mutex.lock(self.io) catch unreachable;
        defer self.tracks_mutex.unlock(self.io);

        const current_track = self.track_manager.current_track;

        if (current_track == null) {
            return;
        }

        current_track.?.seekWhenReady(new_time, true);

        self.sendEventUpdateState(current_track.?.getStatus(), true);

        if (self.has_init_ma_device and c.ma_device_stop(self.ma_device) != c.MA_SUCCESS) {
            return error.CantStopMiniaudio;
        }

        if (self.paused) {
            return;
        }

        try self.device_start();
    }

    pub fn skipToPrevious(self: *Self) void {
        self.previous(true);
    }

    pub fn skipToNext(self: *Self) void {
        self.next(true);
    }

    fn previous(self: *Self, should_reset_old: bool) void {
        self.tracks_mutex.lock(self.io) catch unreachable;
        defer self.tracks_mutex.unlock(self.io);

        const manager = self.track_manager;

        if (manager.current_track == null) {
            return;
        }

        manager.current_track.?.need_reset = should_reset_old;

        if (manager.previous_track == null) {
            return;
        }

        manager.next_tracks.append(manager.allocator, manager.current_track.?) catch return;

        manager.current_track_mutex.lock(self.io) catch unreachable;
        manager.current_track = manager.previous_track;
        manager.current_track_mutex.unlock(self.io);

        manager.previous_track = null;

        self.sendEventUpdateState(if (manager.current_track) |track| track.getStatus() else .idle, true);
    }

    fn next(self: *Self, should_reset_old: bool) void {
        self.tracks_mutex.lock(self.io) catch unreachable;
        defer self.tracks_mutex.unlock(self.io);

        const manager = self.track_manager;

        if (manager.current_track == null) {
            return;
        }

        const next_track = manager.next_tracks.pop() orelse return;

        manager.current_track.?.need_reset = should_reset_old;

        manager.current_track_mutex.lock(self.io) catch unreachable;
        manager.previous_track = manager.current_track;
        manager.current_track = next_track;
        manager.current_track_mutex.unlock(self.io);

        self.sendEventUpdateState(if (manager.current_track) |track| track.getStatus() else .idle, true);
    }

    pub fn setAudios(self: *Self, server_url: []const u8, media_token: []const u8, previous_request: ?MelodinkTrackRequest, current_request: ?MelodinkTrackRequest, next_requests: []const MelodinkTrackRequest) !void {
        self.tracks_mutex.lock(self.io) catch unreachable;
        defer self.tracks_mutex.unlock(self.io);

        try self.track_manager.loads(server_url, media_token, previous_request, current_request, next_requests, self.target_quality, self.pool_threads);
    }

    pub fn setEqualizer(self: *Self, enable: bool, frequencies: []const f64, gains: []const f64) !void {
        self.tracks_mutex.lock(self.io) catch unreachable;
        defer self.tracks_mutex.unlock(self.io);

        try self.equalizer.setSetting(enable, frequencies, gains);

        const current_track = self.track_manager.current_track;

        if (current_track == null) {
            return;
        }

        const track = current_track.?;

        if (self.has_init_ma_device) {
            self.equalizer.deinit();
        }

        try self.equalizer.init(track.getAudioChannelCount(), track.getAudioSampleRate());
    }

    pub fn process(self: *Self) !void {
        self.tracks_mutex.lock(self.io) catch unreachable;
        defer self.tracks_mutex.unlock(self.io);

        if (self.current_quality != self.target_quality) {
            try self.track_manager.swapTracksQuality(self.target_quality, false, self.pool_threads);
            self.current_quality = self.target_quality;
        }

        self.tracks_mutex.unlock(self.io);
        self.tracks_mutex.lock(self.io) catch unreachable;

        const current_track = self.track_manager.current_track;

        if (current_track == null) {
            return;
        }

        const track = current_track.?;

        track.setLoop(self.loop_mode == .one or (self.track_manager.next_tracks.getLastOrNull() != null and self.track_manager.next_tracks.getLast() == track));

        if (track.getStatus() == .idle) {
            try track.open(self.pool_threads);
        }

        if (track.getStatus() != .idle and
            track.getStatus() != .loading and
            !self.isTrackMatchDevice(track))
        {
            try self.initMiniaudio();
        }

        self.sendEventUpdateState(track.getStatus(), false);

        const next_tracks = self.track_manager.next_tracks.items;

        for (0..@min(20, next_tracks.len + 1)) |i| {
            const track_to_load = if (i == 0) track else next_tracks[next_tracks.len - i];

            try self.openAndProcessTrack(track_to_load);

            if (!Player.isTrackBufferedEnough(track_to_load, 16)) {
                return;
            }

            if (i == 0) {
                if (self.track_manager.previous_track) |previous_track| {
                    if (!Player.isTrackBufferedEnough(previous_track, 8)) {
                        try self.openAndProcessTrack(previous_track);
                    }
                }
            }

            if (i >= next_tracks.len) {
                return;
            }

            const next_track = next_tracks[next_tracks.len - 1 - i];

            if (!Player.isTrackBufferedEnough(next_track, 8)) {
                try self.openAndProcessTrack(next_track);
                return;
            }

            if (!Player.isTrackBufferedEnough(track_to_load, TrackMod.FIFO_PRELOAD_DURATION - 1)) {
                return;
            }
        }
    }

    fn isTrackBufferedEnough(track: *Track, wanted: f64) bool {
        if (track.haveFinishToLoadEverything()) {
            return true;
        }

        const ready_to_read = track.getBufferedPlaybackTime() - track.getCurrentPlaybackTime();

        return ready_to_read > wanted or track.haveReachEnd();
    }

    fn openAndProcessTrack(self: *Self, track: *Track) !void {
        if (track.getStatus() == .idle) {
            try track.open(self.pool_threads);
        }
        try track.process(self.pool_threads);
    }

    fn initMiniaudio(self: *Self) !void {
        const current_track = self.track_manager.current_track;

        if (current_track == null) {
            return;
        }

        self.ma_device_mutex.lock(self.io) catch unreachable;
        defer self.ma_device_mutex.unlock(self.io);

        const track = current_track.?;

        self.ma_device_config.playback.format = switch (track.getAudioOutputFormat()) {
            c.AV_SAMPLE_FMT_U8 => c.ma_format_u8,

            c.AV_SAMPLE_FMT_S16 => c.ma_format_s16,

            c.AV_SAMPLE_FMT_S32 => c.ma_format_s32,

            c.AV_SAMPLE_FMT_FLT => c.ma_format_f32,
            else => unreachable,
        };

        self.ma_device_config.playback.channels = @intCast(track.getAudioChannelCount());
        self.ma_device_config.sampleRate = @intCast(track.getAudioSampleRate());

        self.ma_device_config.pUserData = self;

        self.ma_device_config.pulse.pStreamNamePlayback = "Melodink Player";

        self.ma_device_config.dataCallback = &Self.playAudio;

        self.ma_device_config.notificationCallback = &Self.notificationAudio;

        if (self.has_init_ma_device) {
            c.ma_device_uninit(self.ma_device);
            self.equalizer.deinit();
            self.has_init_ma_device = false;
        }

        try self.equalizer.init(track.getAudioChannelCount(), track.getAudioSampleRate());

        if (c.ma_device_init(self.ma_context, &self.ma_device_config, self.ma_device) !=
            c.MA_SUCCESS)
        {
            return error.CantInitMiniaudio;
        }

        self.has_init_ma_device = true;

        _ = c.ma_device_set_master_volume(self.ma_device, @floatCast(self.audio_volume));

        if (!self.paused) {
            self.tracks_mutex.unlock(self.io);
            try self.device_start();
            self.tracks_mutex.lock(self.io) catch unreachable;
        }
    }

    fn isTrackMatchDevice(self: *Self, track: *Track) bool {
        if (track.getStatus() == .idle) {
            return false;
        }

        if (switch (track.getAudioOutputFormat()) {
            c.AV_SAMPLE_FMT_U8 => self.ma_device.playback.format != c.ma_format_u8,

            c.AV_SAMPLE_FMT_S16 => self.ma_device.playback.format != c.ma_format_s16,

            c.AV_SAMPLE_FMT_S32 => self.ma_device.playback.format != c.ma_format_s32,

            c.AV_SAMPLE_FMT_FLT => self.ma_device.playback.format != c.ma_format_f32,
            else => true,
        }) {
            return false;
        }

        if (self.ma_device.playback.channels != track.getAudioChannelCount()) {
            return false;
        }

        return self.ma_device.sampleRate == track.getAudioSampleRate();
    }

    fn playAudio(pDevice: ?*anyopaque, output: ?*anyopaque, _: ?*const anyopaque, frame_count: c.ma_uint32) callconv(.c) void {
        const ma_device: *c.ma_device = @ptrCast(@alignCast(pDevice));

        const self: *Self = @ptrCast(@alignCast(ma_device.*.pUserData));

        const now = std.Io.Clock.now(.awake, self.io).nanoseconds;

        if ((frame_count < 0)) {
            return;
        }

        readAudio(self, output, @intCast(frame_count));

        if (self.equalizer.enable.load(.acquire)) {
            switch (self.ma_device.playback.format) {
                c.ma_format_f32 => self.useEqualizer(@as([*]f32, @ptrCast(@alignCast(output))), frame_count),
                c.ma_format_s16 => self.useEqualizer(@as([*]i16, @ptrCast(@alignCast(output))), frame_count),
                c.ma_format_s24 => self.useEqualizer(@as([*]i24, @ptrCast(@alignCast(output))), frame_count),
                c.ma_format_s32 => self.useEqualizer(@as([*]i32, @ptrCast(@alignCast(output))), frame_count),
                c.ma_format_u8 => self.useEqualizer(@as([*]u8, @ptrCast(@alignCast(output))), frame_count),
                else => {},
            }
        }

        if (std.Io.Clock.now(.awake, self.io).nanoseconds - now > std.time.ns_per_ms * 10) {
            self.sendEventUpdateState(.buffering, true);
        }
    }

    fn useEqualizer(self: *Self, out: anytype, frame_count: c.ma_uint32) void {
        for (0..self.ma_device.playback.channels) |ch| {
            for (0..frame_count) |i| {
                out[i * self.ma_device.playback.channels + ch] = self.equalizer.process(out[i * self.ma_device.playback.channels + ch], ch);
            }
        }
    }

    fn readAudio(self: *Self, output: ?*anyopaque, frame_count: u64) void {
        if ((frame_count < 0)) {
            return;
        }

        var remaining_frame: u64 = undefined;

        self.track_manager.current_track_mutex.lock(self.io) catch unreachable;

        const opt_current_track = self.*.track_manager.current_track;

        if (opt_current_track == null) {
            self.track_manager.current_track_mutex.unlock(self.io);
            return;
        }

        const current_track = opt_current_track.?;

        if (!self.isTrackMatchDevice(current_track)) {
            self.track_manager.current_track_mutex.unlock(self.io);
            return;
        }

        const frame_read, const haveLoopOnItself = current_track.getAudioFrame(@ptrCast(@alignCast(@constCast(&output))), @intCast(frame_count)) catch |err| {
            std.log.warn("{}", .{err});
            self.track_manager.current_track_mutex.unlock(self.io);
            return;
        };

        if (frame_read <= 0) {
            self.sendEventUpdateState(current_track.getStatus(), false);
        }

        const next_track = self.track_manager.next_tracks.getLastOrNull();

        if ((next_track != null and next_track.? == current_track) and haveLoopOnItself) {
            self.track_manager.current_track_mutex.unlock(self.io);
            self.next(false);
            self.sendEventAudioChanged();
            return;
        }

        if (haveLoopOnItself) {
            self.sendEventUpdateState(current_track.getStatus(), true);
        }

        if (frame_read < 0 or self.loop_mode == .one) {
            self.track_manager.current_track_mutex.unlock(self.io);
            return;
        }

        remaining_frame = frame_count - frame_read;

        if (!current_track.haveReachEnd()) {
            self.track_manager.current_track_mutex.unlock(self.io);
            return;
        }

        if (next_track == null) {
            self.track_manager.current_track_mutex.unlock(self.io);
            return;
        }

        self.track_manager.current_track_mutex.unlock(self.io);

        self.next(true);
        self.sendEventAudioChanged();

        if (remaining_frame == 0) {
            return;
        }

        if (self.isTrackMatchDevice(self.track_manager.current_track.?)) {
            self.readAudio(output, remaining_frame);
        }
    }

    fn notificationAudio(pNotification: ?*const anyopaque) callconv(.c) void {
        const ma_device_notification: *const c.ma_device_notification = @ptrCast(@alignCast(pNotification));

        if (ma_device_notification.type != c.ma_device_notification_type_interruption_began) {
            return;
        }

        const self: *Self = @ptrCast(@alignCast(ma_device_notification.*.pDevice.*.pUserData));

        self.pause() catch |err| {
            std.log.warn("Unable to pause : {}", .{err});
            return;
        };

        self.track_manager.current_track_mutex.lock(self.io) catch unreachable;
        defer self.track_manager.current_track_mutex.unlock(self.io);

        const opt_current_track = self.*.track_manager.current_track;

        if (opt_current_track == null) {
            return;
        }

        const current_track = opt_current_track.?;

        self.sendEventUpdateState(current_track.getStatus(), true);
    }

    pub fn getIsPlaying(self: *Self) bool {
        if (self.getCurrentState() == .completed) {
            return false;
        }
        return !self.paused;
    }

    pub fn setLoopMode(self: *Self, mode: LoopMode) void {
        self.loop_mode = mode;

        self.sendEventUpdateState(if (self.track_manager.current_track) |track| track.getStatus() else .idle, true);
    }

    pub fn getLoopMode(self: *Self) LoopMode {
        return self.loop_mode;
    }

    pub fn setQuality(self: *Self, quality: TrackQuality) !void {
        self.target_quality = quality;
    }

    pub fn getCurrentPosition(self: *Self) f64 {
        self.track_manager.current_track_mutex.lock(self.io) catch unreachable;
        defer self.track_manager.current_track_mutex.unlock(self.io);

        const current_track = self.track_manager.current_track;

        if (current_track == null) {
            return 0;
        }

        return current_track.?.getCurrentPlaybackTime();
    }

    pub fn getBufferedPosition(self: *Self) f64 {
        self.track_manager.current_track_mutex.lock(self.io) catch unreachable;
        defer self.track_manager.current_track_mutex.unlock(self.io);

        const current_track = self.track_manager.current_track;

        if (current_track == null) {
            return 0;
        }

        return current_track.?.getBufferedPlaybackTime();
    }

    pub fn getCurrentState(self: *Self) TrackStatus {
        self.track_manager.current_track_mutex.lock(self.io) catch unreachable;
        defer self.track_manager.current_track_mutex.unlock(self.io);

        const current_track = self.track_manager.current_track;

        if (current_track == null) {
            return .idle;
        }

        return current_track.?.getStatus();
    }

    pub fn setVolume(self: *Self, volume: f64) void {
        var clamped_volume = volume;

        if (volume < 0.0) {
            clamped_volume = 0.0;
        } else if (volume > 1.0) {
            clamped_volume = 1.0;
        }

        self.ma_device_mutex.lock(self.io) catch unreachable;
        defer self.ma_device_mutex.unlock(self.io);

        self.audio_volume = clamped_volume;
        _ = c.ma_device_set_master_volume(self.ma_device, @floatCast(self.audio_volume));

        self.sendEventUpdateState(if (self.track_manager.current_track) |track| track.getStatus() else .idle, true);
    }

    pub fn getVolume(self: *Self) f64 {
        return self.audio_volume;
    }

    pub fn getDebugTracks(self: *Self) []DebugTrack {
        self.tracks_mutex.lock(self.io) catch unreachable;
        defer self.tracks_mutex.unlock(self.io);

        var tracks: std.ArrayList(*Track) = .empty;
        defer tracks.deinit(self.allocator);

        const manager = self.track_manager;

        if (manager.previous_track != null) {
            tracks.append(self.allocator, manager.previous_track.?) catch @panic("Couldn't resize debug tracks array");
        }
        if (manager.current_track != null) {
            tracks.append(self.allocator, manager.current_track.?) catch @panic("Couldn't resize debug tracks array");
        }
        for (0..manager.next_tracks.items.len) |i| {
            tracks.append(self.allocator, manager.next_tracks.items[manager.next_tracks.items.len - 1 - i]) catch @panic("Couldn't resize debug tracks array");
        }

        self.debug_tracks.resize(self.allocator, tracks.items.len) catch {
            @panic("Couldn't resize debug tracks array");
        };

        for (0.., tracks.items) |i, track| {
            var cache_hit_ratio: f64 = undefined;

            if (track.downloaded_path != null) {
                cache_hit_ratio = std.math.nan(f64);
            } else if (track.cache_avio.cache_hits != 0 or track.cache_avio.cache_misses != 0) {
                cache_hit_ratio = @as(f64, @floatFromInt(track.cache_avio.cache_hits)) / @as(f64, @floatFromInt(track.cache_avio.cache_hits + track.cache_avio.cache_misses));
            }

            self.debug_tracks.items[i] = .{
                .id = track.id.ptr,
                .id_len = track.id.len,
                .quality = track.quality,
                .cache_hit_ratio = cache_hit_ratio,
                .current_track = manager.current_track != null and track == manager.current_track.?,
                .status = track.status,
                .current_playback = track.getCurrentPlaybackTime(),
                .buffered_playback = track.getBufferedPlaybackTime(),
                .sample_format = switch (track.getAudioOutputFormat()) {
                    c.AV_SAMPLE_FMT_U8 => .u8,
                    c.AV_SAMPLE_FMT_S16 => .s16,
                    c.AV_SAMPLE_FMT_S32 => .s32,
                    c.AV_SAMPLE_FMT_FLT => .flt,
                    else => .flt,
                },
                .sample_size = track.getAudioSampleSize(),
                .sample_rate = track.getAudioSampleRate(),
                .channel_count = track.getAudioChannelCount(),
            };
        }

        return self.debug_tracks.items;
    }
};

const t = std.testing;

test "verify setAudios" {
    var threaded: std.Io.Threaded = .init(t.allocator, .{});
    defer threaded.deinit();

    var player = try Player.new(t.allocator, threaded.io(), null);
    defer player.free();

    const server_url = "https://melodink.com";

    const track_manager = player.track_manager;

    try t.expectEqual(null, track_manager.current_track);

    try player.setAudios(server_url, "", null, .{ .id = "1" }, &.{});

    const track1 = track_manager.manage_loaded_tracks.get("1").?;

    try t.expectEqual(1, track_manager.manage_loaded_tracks.count());
    try t.expectEqual(track1, track_manager.current_track.?);
    try t.expectEqual(null, track_manager.previous_track);
    try t.expectEqual(0, track_manager.next_tracks.items.len);

    try player.setAudios(server_url, "", null, .{ .id = "1" }, &.{ .{ .id = "2" }, .{ .id = "3" } });

    const track2 = track_manager.manage_loaded_tracks.get("2").?;
    const track3 = track_manager.manage_loaded_tracks.get("3").?;

    try t.expectEqual(3, track_manager.manage_loaded_tracks.count());
    try t.expectEqual(track1, track_manager.manage_loaded_tracks.get("1").?);
    try t.expectEqual(track1, track_manager.current_track.?);
    try t.expectEqual(track3, track_manager.next_tracks.items[0]);
    try t.expectEqual(track2, track_manager.next_tracks.items[1]);

    player.skipToNext();

    try t.expectEqual(track2, track_manager.current_track.?);
    try t.expectEqual(track1, track_manager.previous_track.?);
    try t.expectEqual(1, track_manager.next_tracks.items.len);
    try t.expectEqual(track3, track_manager.next_tracks.items[0]);

    player.skipToPrevious();

    try t.expectEqual(track1, track_manager.current_track.?);
    try t.expectEqual(null, track_manager.previous_track);
    try t.expectEqual(track3, track_manager.next_tracks.items[0]);
    try t.expectEqual(track2, track_manager.next_tracks.items[1]);

    try player.setAudios(server_url, "", .{ .id = "2" }, .{ .id = "3" }, &.{.{ .id = "88" }});

    try t.expectEqual(3, track_manager.manage_loaded_tracks.count());
    try t.expectEqual(track2, track_manager.previous_track.?);
    try t.expectEqual(track3, track_manager.current_track.?);
    try t.expectEqual(track_manager.manage_loaded_tracks.get("88").?, track_manager.next_tracks.items[0]);

    try player.setAudios(server_url, "", null, .{ .id = "88" }, &.{.{ .id = "88" }});

    try t.expectEqual(1, track_manager.manage_loaded_tracks.count());
    try t.expectEqual(track_manager.current_track.?, track_manager.next_tracks.items[0]);

    try player.setAudios(server_url, "", null, null, &.{});

    try t.expectEqual(0, track_manager.manage_loaded_tracks.count());
    try t.expectEqual(null, track_manager.current_track);
}
