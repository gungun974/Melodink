const std = @import("std");

const Self = @This();

group: std.Io.Group = .init,

pub fn spawn(self: *Self, io: std.Io, comptime function: anytype, args: anytype) void {
    self.group.async(io, function, args);
}

pub fn deinit(self: *Self, io: std.Io) void {
    self.group.cancel(io);
}
