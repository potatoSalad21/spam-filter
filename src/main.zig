const std = @import("std");
const Io = std.Io;

const spam = @import("spam");

pub fn addFileToBag(io: std.Io, gpa: std.mem.Allocator, dir: Io.Dir, file_path: []const u8, bag: *std.StringHashMap(usize)) !void {
    const file = try dir.openFile(io, file_path, .{});
    defer file.close(io);

    var read_buf: [1024]u8 = undefined;
    var fread = file.reader(io, &read_buf);
    const reader = &fread.interface;

    while (try reader.takeDelimiter(' ')) |token| {
        if (token.len == 0) continue;
        const entry = try bag.*.getOrPut(token);
        if (entry.found_existing) {
            entry.value_ptr.* += 1;
        } else {
            entry.key_ptr.* = try gpa.dupe(u8, token);
            entry.value_ptr.* = 1;
        }
    }
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const gpa = init.gpa;

    const dir = try Io.Dir.cwd().openDir(io, "enron1/", .{ .iterate = true });
    defer dir.close(io);

    var bag: std.StringHashMap(usize) = .init(gpa);
    defer {
        var it = bag.keyIterator();
        while (it.next()) |key| {
            gpa.free(key.*);
        }
        bag.deinit();
    }

    var dir_it = dir.iterate();
    while (try dir_it.next(io)) |e| {
        if (e.kind != .file) continue;
        try addFileToBag(io, gpa, dir, e.name, &bag);
    }

    var map_it = bag.iterator();
    while (map_it.next()) |e| {
        std.debug.print("{s} -> {d}\n", .{ e.key_ptr.*, e.value_ptr.* });
    }
}
