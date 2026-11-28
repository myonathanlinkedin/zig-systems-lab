const std = @import("std");
const core = @import("core.zig");

// Simple deterministic entry point with exhaustive assertions.
pub fn main() !void {
    // ---------- Single‑threaded sanity checks ----------
    var q = core.SPSCQueue(u32, 8).init();

    // Enqueue two items.
    std.debug.assert(q.enqueue(1));
    std.debug.assert(q.enqueue(2));

    // Dequeue and verify order.
    const a = q.dequeue() orelse @panic("unexpected empty queue");
    std.debug.assert(a == 1);
    const b = q.dequeue() orelse @panic("unexpected empty queue");
    std.debug.assert(b == 2);

    // Queue should now be empty.
    std.debug.assert(q.dequeue() == null);

    // Fill the queue completely.
    for (0..8) |_| {
        std.debug.assert(q.enqueue(42));
    }
    // Next enqueue must fail (full).
    std.debug.assert(!q.enqueue(99));

    // Empty the queue completely.
    for (0..8) |_| {
        std.debug.assert(q.dequeue() != null);
    }
    std.debug.assert(q.dequeue() == null);

    // ---------- Multi‑threaded producer/consumer ----------
    const total = 100_000;
    var q2 = core.SPSCQueue(usize, 1024).init();

    // Producer thread: spin‑wait until space is available.
    const producer = try std.Thread.spawn(.{}, struct {
        fn run(q: *core.SPSCQueue(usize, 1024), total: usize) void {
            var i: usize = 0;
            while (i < total) : (i += 1) {
                while (!q.enqueue(i)) {} // busy‑wait
            }
        }
    }.run, .{ &q2, total });

    // Consumer thread: verifies strict FIFO order.
    const consumer = try std.Thread.spawn(.{}, struct {
        fn run(q: *core.SPSCQueue(usize, 1024), total: usize) void {
            var expected: usize = 0;
            while (expected < total) {
                if (q.dequeue()) |v| {
                    std.debug.assert(v == expected);
                    expected += 1;
                }
            }
        }
    }.run, .{ &q2, total });

    // Wait for both threads to finish.
    try producer.wait();
    try consumer.wait();

    // Final sanity: queue must be empty.
    std.debug.assert(q2.dequeue() == null);
}
