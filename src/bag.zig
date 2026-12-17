const std = @import("std");
const Io = std.Io;

const Tokenizer = @import("tokenizer.zig").Tokenizer;

pub const Bag = struct {
    allocator: std.mem.Allocator,
    words: std.StringHashMap(usize),
    total_words: usize = 0,
    doc_cnt: usize = 0,

    pub fn init(allocator: std.mem.Allocator) Bag {
        return .{
            .allocator = allocator,
            .words = .init(allocator),
        };
    }

    pub fn deinit(self: *Bag) void {
        var it = self.words.keyIterator();
        while (it.next()) |key| {
            self.allocator.free(key.*);
        }
        self.words.deinit();
    }

    pub fn add(self: *Bag, word: []const u8) !void {
        if (word.len == 0) return;

        if (self.words.getPtr(word)) |cnt| {
            cnt.* += 1;
            return;
        }

        const owned = try self.allocator.dupe(u8, word);
        errdefer self.allocator.free(owned);

        try self.words.put(owned, 1);

        self.total_words += 1;
    }

    pub fn get(self: *Bag, key: []const u8) ?usize {
        if (self.words.getPtr(key)) |cnt| {
            return cnt.*;
        }
        return null;
    }

    pub fn unionVocabSize(a: *Bag, b: *Bag) usize {
        var n = b.words.count();
        var it = a.words.keyIterator();
        while (it.next()) |key| {
            if (!b.words.contains(key.*))
                n += 1;
        }
        return n;
    }
};

pub fn addFileToBag(
    io: std.Io,
    dir: Io.Dir,
    allocator: std.mem.Allocator,
    file_path: []const u8,
    bag: *Bag,
) !void {
    const file = try dir.openFile(io, file_path, .{});
    defer file.close(io);

    var read_buf: [4096]u8 = undefined;
    var reader = file.reader(io, &read_buf);

    var tokenizer = Tokenizer.init(allocator, &reader.interface);
    defer tokenizer.deinit();

    while (try tokenizer.next()) |token| {
        try bag.add(token);
    }

    bag.doc_cnt += 1;
}

pub fn addDirToBag(
    io: std.Io,
    gpa: std.mem.Allocator,
    path: []const u8,
    bag: *Bag,
) !void {
    const dir = try Io.Dir.cwd().openDir(io, path, .{ .iterate = true });
    defer dir.close(io);

    var walker = try dir.walk(gpa);
    defer walker.deinit();
    while (try walker.next(io)) |e| {
        if (e.kind != .file) continue;
        try addFileToBag(io, dir, gpa, e.path, bag);
    }
}
