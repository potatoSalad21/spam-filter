const std = @import("std");

pub const Tokenizer = struct {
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

    const min_len = 2;

    const stop_words = [_][]const u8{
        "the",     "and",   "for",   "are",     "but",    "not",    "you",
        "all",     "any",   "can",   "had",     "her",    "was",    "one",
        "our",     "out",   "has",   "have",    "him",    "his",    "how",
        "its",     "who",   "did",   "get",     "she",    "too",    "use",
        "that",    "with",  "this",  "from",    "they",   "will",   "would",
        "there",   "their", "what",  "about",   "which",  "when",   "were",
        "been",    "than",  "then",  "them",    "these",  "those",  "into",
        "your",    "some",  "could", "other",   "also",   "just",   "more",
        "only",    "over",  "such",  "very",    "here",   "where",  "while",
        "being",   "does",  "each",  "because", "before", "after",  "should",
        "is",      "it",    "in",    "to",      "of",     "on",     "at",
        "an",      "as",    "be",    "by",      "or",     "if",     "so",
        "we",      "he",    "me",    "my",      "no",     "do",     "up",
        "am",      "us",    "re",    "ll",      "ve",     "don",    "didn",
        "doesn",   "isn",   "wasn",  "aren",    "won",    "couldn", "wouldn",
        "shouldn", "hasn",  "haven",
    };

    fn isTokenChar(c: u8) bool {
        return std.ascii.isAlphanumeric(c);
    }

    fn isStopWord(tok: []const u8) bool {
        for (stop_words) |w| {
            if (std.mem.eql(u8, tok, w))
                return true;
        }
        return false;
    }

    pub fn next(self: *Tokenizer) !?[]const u8 {
        while (try self.nextRaw()) |tok| {
            if (tok.len < min_len) continue;
            if (isStopWord(tok)) continue;

            return tok;
        }
        return null;
    }

    fn nextRaw(self: *Tokenizer) !?[]const u8 {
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

            if (!isTokenChar(byte)) {
                if (self.token.items.len == 0) continue;
                return self.token.items;
            }

            try self.token.append(self.allocator, std.ascii.toLower(byte));
        }
    }
};
