const std = @import("std");
const Io = std.Io;

const spam = @import("spam");

const Bag = struct {
    allocator: std.mem.Allocator,
    words: std.StringHashMap(usize),
    total_words: usize = 0,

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

    pub fn totalCount(self: *Bag) usize {
        var cnt: usize = 0;
        var it = self.words.valueIterator();
        while (it.next()) |val| {
            cnt += val.*;
        }
        return cnt;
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

            try self.token.append(self.allocator, std.ascii.toLower(byte));
        }
    }
};

// TODO: move bag functions into struct maybe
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

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const gpa = init.gpa;

    var spamBag = Bag.init(gpa);
    defer spamBag.deinit();
    var hamBag = Bag.init(gpa);
    defer hamBag.deinit();

    try addDirToBag(io, gpa, "./enron1/spam", &spamBag);
    try addDirToBag(io, gpa, "./enron1/ham", &hamBag);

    const file = try Io.Dir.cwd().openFile(io, "./enron2/ham/0004.1999-12-10.kaminski.ham.txt", .{});
    // const file = try Io.Dir.cwd().openFile(io, "./enron2/spam/0008.2001-06-12.SA_and_HP.spam.txt", .{});
    defer file.close(io);

    var buf: [1024]u8 = undefined;
    var r: Io.File.Reader = file.reader(io, &buf);

    var tokenizer = Tokenizer.init(gpa, &r.interface);
    defer tokenizer.deinit();

    var dp: f64 = 0.0; // log probability
    var ham_dp: f64 = 0.0;
    var spam_dp: f64 = 0.0;

    const ham_total = hamBag.totalCount();
    const spam_total = spamBag.totalCount();
    const total_cnt = ham_total + spam_total;

    const ham_p = @log(@as(f64, @floatFromInt(ham_total)) / @as(f64, @floatFromInt(total_cnt)));
    const spam_p = @log(@as(f64, @floatFromInt(spam_total)) / @as(f64, @floatFromInt(total_cnt)));

    // TODO: fix this shit im sleepy
    while (try tokenizer.next()) |token| {
        const spam_cnt = spamBag.get(token) orelse 0;
        const ham_cnt = hamBag.get(token) orelse 0;

        if (spam_cnt != 0)
            spam_dp += @log(@as(f64, @floatFromInt(spam_cnt)) / @as(f64, @floatFromInt(spam_total)));
        if (ham_cnt != 0)
            ham_dp += @log(@as(f64, @floatFromInt(ham_cnt)) / @as(f64, @floatFromInt(ham_total)));

        if (spam_cnt + ham_cnt != 0)
            dp += @log(@as(f64, @floatFromInt(spam_cnt + ham_cnt)) /
                @as(f64, @floatFromInt(total_cnt)));
    }

    std.debug.print("prob of spam -> {d}\n", .{spam_dp + spam_p - dp});
    std.debug.print("prob of ham -> {d}\n", .{ham_dp + ham_p - dp});
}
