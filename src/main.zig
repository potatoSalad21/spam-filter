const std = @import("std");
const Io = std.Io;

const spam = @import("spam");

const Bag = struct {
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

// TODO: improve tokenization so neutral words and punctuation doesn't contribute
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

// log P(w | class)
pub fn logLikelihood(bag: *Bag, token: []const u8, vocab: usize) f64 {
    const cnt: f64 = @floatFromInt(bag.get(token) orelse 0);
    const denom: f64 = @floatFromInt(bag.total_words + vocab);

    return @log((cnt + 1.0) / denom);
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const gpa = init.gpa;

    var spam_bag = Bag.init(gpa);
    defer spam_bag.deinit();
    var ham_bag = Bag.init(gpa);
    defer ham_bag.deinit();

    var i: i32 = 2;
    while (i <= 5) {
        var buf: [64]u8 = undefined;
        var path = try std.fmt.bufPrint(&buf, "./enron{d}/spam", .{i});
        try addDirToBag(io, gpa, path, &spam_bag);

        buf = undefined;
        path = try std.fmt.bufPrint(&buf, "./enron{d}/ham", .{i});
        try addDirToBag(io, gpa, path, &ham_bag);

        i += 1;
    }

    const file = try Io.Dir.cwd().openFile(io, "./enron6/spam/0024.2004-08-02.BG.spam.txt", .{});
    defer file.close(io);

    var buf: [1024]u8 = undefined;
    var r: Io.File.Reader = file.reader(io, &buf);

    var tokenizer = Tokenizer.init(gpa, &r.interface);
    defer tokenizer.deinit();

    const vocab = spam_bag.unionVocabSize(&ham_bag);

    const spam_docs: f64 = @floatFromInt(spam_bag.doc_cnt);
    const ham_docs: f64 = @floatFromInt(ham_bag.doc_cnt);
    const total_docs = spam_docs + ham_docs;

    var spam_score: f64 = @log(spam_docs / total_docs);
    var ham_score: f64 = @log(ham_docs / total_docs);

    while (try tokenizer.next()) |tok| {
        if (spam_bag.get(tok) == null or ham_bag.get(tok) == null)
            continue;

        spam_score += logLikelihood(&spam_bag, tok, vocab);
        ham_score += logLikelihood(&ham_bag, tok, vocab);
    }

    const spam_p = 1.0 / (1.0 + @exp(ham_score - spam_score));

    std.debug.print("log score spam -> {d}\n", .{spam_score});
    std.debug.print("log score ham -> {d}\n", .{ham_score});
    std.debug.print("P(spam | email) -> {d}\n", .{spam_p});

    std.debug.print("Result: {s}\n", .{if (spam_score > ham_score) "ts spam" else "ham"});
}
