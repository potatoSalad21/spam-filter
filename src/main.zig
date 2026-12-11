const std = @import("std");
const Io = std.Io;

const spam = @import("spam");

pub fn main(init: std.process.Init) !void {
    _ = init;
    std.debug.print("fuck spam", .{});
}
