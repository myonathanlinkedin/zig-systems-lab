const std = @import("std");
const core = @import("core.zig");

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer std.debug.assert(!gpa.deinit());
    const allocator = &gpa.allocator;

    // Initialise Hazard Manager for a single logical thread (id = 0)
    var hm = core.HazardManager.init(allocator);
    defer {
        // Clean up any remaining retired nodes
        var i: usize = 0;
        while (i < core.HazardManager.MAX_THREADS) : (i += 1) {
            hm.retireLists[i].list.deinit();
        }
    }

    var stack = core.Stack.init(allocator, &hm, 0);

    // ----- Basic push/pop correctness -----
    try stack.push(10);
    try stack.push(20);
    try stack.push(30);

    var v = try stack.pop();
    std.debug.assert(v.? == 30);
    v = try stack.pop();
    std.debug.assert(v.? == 20);
    v = try stack.pop();
    std.debug.assert(v.? == 10);
    v = try stack.pop();
    std.debug.assert(v == null);

    // ----- Stress test with reclamation -----
    const N = 1000;
    var i: usize = 0;
    while (i < N) : (i += 1) {
        try stack.push(@intCast(i32, i));
    }
    i = 0;
    while (i < N) : (i += 1) {
        const val = try stack.pop();
        std.debug.assert(val.? == @intCast(i32, N - 1 - i));
    }
    // After all pops, retire list should be empty (scan runs on last retire)
    std.debug.assert(hm.retireLists[0].list.items.len == 0);

    // ----- Re‑use after emptying -----
    try stack.push(42);
    v = try stack.pop();
    std.debug.assert(v.? == 42);
}
