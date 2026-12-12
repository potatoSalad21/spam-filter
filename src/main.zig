const std = @import("std");
const Io = std.Io;

const spam = @import("spam");

const Bag = struct {
    allocator: std.mem.Allocator,
    words: std.StringHashMap(usize),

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
    }
};

const Tokenizer = struct {
    allocator: std.mem.Allocator,
    reader: *std.Io.Reader,
    token: std.ArrayList(u8) = .empty,
    finished: bool = false,

    pub fn init(
        allocator: std.mem.Allocator,
        reader: *std.Io.Reader,
    ) Tokenizer {
        return .{
            .allocator = allocator,
            .reader = reader,
        };
    }

    pub fn deinit(self: *Tokenizer) void {
        self.token.deinit(self.allocator);
    }

    pub fn isWhitespace(c: u8) bool {
        return switch (c) {
            ' ', '\t', '\n', '\r' => true,
            else => false,
        };
    }

    pub fn next(self: *Tokenizer) !?[]const u8 {
        if (self.finished) return null;
        self.token.clearRetainingCapacity();

        while (true) {
            const byte = self.reader.takeByte() catch |err| switch (err) {
                error.EndOfStream => {
                    self.finished = true;
                    if (self.token.items.len == 0) return null;
                    return self.token.items;
                },
                else => return err,
            };

            if (isWhitespace(byte)) {
                if (self.token.items.len == 0) continue;
                const result = self.token.items;

                return result;
            }

            try self.token.append(self.allocator, byte);
        }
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
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const gpa = init.gpa;

    const dir = try Io.Dir.cwd().openDir(io, "./enron1/", .{ .iterate = true });
    defer dir.close(io);

    var bag = Bag.init(gpa);
    defer bag.deinit();

    var walker = try dir.walk(gpa);
    defer walker.deinit();
    while (try walker.next(io)) |e| {
        if (e.kind != .file) continue;
        try addFileToBag(io, dir, gpa, e.path, &bag);
    }

    // temp debug stuff
    var map_it = bag.words.iterator();
    while (map_it.next()) |e| {
        std.debug.print("{s} -> {d}\n", .{ e.key_ptr.*, e.value_ptr.* });
    }
}
