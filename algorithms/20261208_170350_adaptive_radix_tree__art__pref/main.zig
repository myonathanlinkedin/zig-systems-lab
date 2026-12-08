const std = @import("std");
const core = @import("core.zig");

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var art = core.Art.init(allocator);
    defer art.deinit();

    try testBasicInsertGet(allocator);
    try testOverwrite(allocator);
    try testRemove(allocator);
    try testPrefixCompression(allocator);
    try testEdgeCases(allocator);
    try testLargeScale(allocator);

    std.debug.print("All tests passed.\n", .{});
}

fn testBasicInsertGet(allocator: std.mem.Allocator) !void {
    var art = core.Art.init(allocator);
    defer art.deinit();

    try art.insert("hello", 1);
    try art.insert("world", 2);
    try art.insert("help", 3);

    std.debug.assert(art.get("hello") == 1);
    std.debug.assert(art.get("world") == 2);
    std.debug.assert(art.get("help") == 3);
    std.debug.assert(art.get("hel") == null);
    std.debug.assert(art.get("h") == null);
    std.debug.assert(art.size == 3);
}

fn testOverwrite(allocator: std.mem.Allocator) !void {
    var art = core.Art.init(allocator);
    defer art.deinit();

    try art.insert("key", 1);
    try art.insert("key", 2);
    std.debug.assert(art.get("key") == 2);
    std.debug.assert(art.size == 1);
}

fn testRemove(allocator: std.mem.Allocator) !void {
    var art = core.Art.init(allocator);
    defer art.deinit();

    try art.insert("abc", 1);
    try art.insert("abd", 2);
    try art.insert("xyz", 3);

    std.debug.assert(art.remove("abc") == true);
    std.debug.assert(art.get("abc") == null);
    std.debug.assert(art.size == 2);

    std.debug.assert(art.remove("nonexistent") == false);
    std.debug.assert(art.size == 2);
}

fn testPrefixCompression(allocator: std.mem.Allocator) !void {
    var art = core.Art.init(allocator);
    defer art.deinit();

    try art.insert("abcdef", 1);
    try art.insert("abcxyz", 2);
    try art.insert("ab", 3);

    std.debug.assert(art.get("abcdef") == 1);
    std.debug.assert(art.get("abcxyz") == 2);
    std.debug.assert(art.get("ab") == 3);
    std.debug.assert(art.size == 3);
}

fn testEdgeCases(allocator: std.mem.Allocator) !void {
    var art = core.Art.init(allocator);
    defer art.deinit();

    try art.insert("", 0);
    std.debug.assert(art.get("") == 0);
    std.debug.assert(art.size == 1);

    try art.insert("a", 1);
    std.debug.assert(art.get("a") == 1);
    std.debug.assert(art.size == 2);

    std.debug.assert(art.get("") == 0);
}

fn testLargeScale(allocator: std.mem.Allocator) !void {
    var art = core.Art.init(allocator);
    defer art.deinit();

    const N: usize = 1000;
    var keys: [N][]const u8 = undefined;
    for (0..N) |i| {
        const buf = std.fmt.allocPrint(allocator, "key_{d}", .{i}) catch unreachable;
        keys[i] = buf;
        try art.insert(buf, i);
    }
    defer for (keys) |k| allocator.free(k);

    std.debug.assert(art.size == N);
    for (0..N) |i| {
        const buf = std.fmt.allocPrint(allocator, "key_{d}", .{i}) catch unreachable;
        defer allocator.free(buf);
        std.debug.assert(art.get(buf) == i);
    }
}
