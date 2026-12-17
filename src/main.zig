const std = @import("std");
const Io = std.Io;

const spam = @import("spam");
const bag_m = @import("bag.zig");
const Bag = bag_m.Bag;
const Tokenizer = @import("tokenizer.zig").Tokenizer;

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

    var i: i32 = 1;
    while (i <= 5) {
        var buf: [64]u8 = undefined;
        var path = try std.fmt.bufPrint(&buf, "./enron{d}/spam", .{i});
        try bag_m.addDirToBag(io, gpa, path, &spam_bag);

        buf = undefined;
        path = try std.fmt.bufPrint(&buf, "./enron{d}/ham", .{i});
        try bag_m.addDirToBag(io, gpa, path, &ham_bag);

        i += 1;
    }

    // test file
    const file = try Io.Dir.cwd().openFile(io, "./enron6/spam/0021.2004-08-02.BG.spam.txt", .{});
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
    std.debug.print("P(spam | email) -> {d:.5}\n", .{spam_p});

    std.debug.print("Result: {s}\n", .{if (spam_score > ham_score) "ts spam" else "ham"});
}
