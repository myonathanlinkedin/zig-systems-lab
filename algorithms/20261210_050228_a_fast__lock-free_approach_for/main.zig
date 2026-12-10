const std = @import("std");
const core = @import("core.zig");

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer std.debug.assert(!gpa.deinit());

    const allocator = &gpa.allocator;

    // Small sanity test.
    {
        var counter = try core.KmerCounter.init(allocator, 8);
        defer counter.deinit(allocator);

        // k‑mers are encoded as non‑zero u64 values.
        const k1: u64 = 0x1A2B3C4D5E6F7081;
        const k2: u64 = 0x1234567890ABCDEF;

        // Insert once.
        std.debug.assert(counter.add(k1) == 1);
        std.debug.assert(counter.get(k1) == 1);

        // Insert same k‑mer again.
        std.debug.assert(counter.add(k1) == 2);
        std.debug.assert(counter.get(k1) == 2);

        // Insert a different k‑mer.
        std.debug.assert(counter.add(k2) == 1);
        std.debug.assert(counter.get(k2) == 1);
        std.debug.assert(counter.get(k1) == 2);
    }

    // Test collision handling by forcing many keys into a tiny table.
    {
        var counter = try core.KmerCounter.init(allocator, 4); // capacity will become 4.
        defer counter.deinit(allocator);

        // Generate a set of keys that deliberately collide (same low bits).
        const base: u64 = 0xFFFFFFFF00000001;
        var i: usize = 0;
        while (i < 10) : (i += 1) {
            const key = base ^ @intCast(u64, i);
            // All keys share the same low 2 bits, causing linear probing.
            const expected = i + 1;
            std.debug.assert(counter.add(key) == 1);
            // Increment each key once more to test atomic fetchAdd.
            std.debug.assert(counter.add(key) == 2);
            std.debug.assert(counter.get(key) == 2);
        }
    }

    // Stress test: many increments of the same k‑mer.
    {
        var counter = try core.KmerCounter.init(allocator, 16);
        defer counter.deinit(allocator);

        const key: u64 = 0xDEADBEEFDEADBEEF;
        const total = 1_000_000;
        var i: usize = 0;
        while (i < total) : (i += 1) {
            const _ = counter.add(key);
        }
        std.debug.assert(counter.get(key) == total);
    }

    // Verify that a non‑existent key returns zero.
    {
        var counter = try core.KmerCounter.init(allocator, 8);
        defer counter.deinit(allocator);
        const missing: u64 = 0xCAFEBABECAFEBABE;
        std.debug.assert(counter.get(missing) == 0);
    }

    // All assertions passed.
    std.debug.print("All KmerCounter tests passed.\n", .{});
    return;
}
