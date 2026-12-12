const std = @import("std");
const Io = std.Io;

const spam = @import("spam");

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const gpa = init.gpa;

    const file = try Io.Dir.cwd().openFile(io, "enron1/ham/0003.1999-12-14.farmer.ham.txt", .{});
    defer file.close(io);

    var readBuf: [1024]u8 = undefined;
    var fread = file.reader(io, &readBuf);
    const reader = &fread.interface;

    var freq: std.StringHashMap(i32) = .init(gpa);
    defer freq.deinit();

    while (try reader.takeDelimiter(' ')) |line| {
        const entry = try freq.getOrPut(line);
        if (entry.found_existing) {
            entry.value_ptr.* += 1;
        } else {
            entry.value_ptr.* = 1;
        }
    }

    var it = freq.iterator();
    while (it.next()) |e| {
        std.debug.print("{s} -> {d}\n", .{ e.key_ptr.*, e.value_ptr.* });
    }
}
