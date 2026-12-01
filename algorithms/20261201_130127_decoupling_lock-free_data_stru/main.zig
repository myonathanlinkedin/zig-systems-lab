const std = @import("std");
const core = @import("core.zig");

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer std.debug.assert(!gpa.deinit());

    const allocator = &gpa.allocator;

    var stack = core.Stack.init();
    var reclaimer = core.SimpleReclaimer{
        .allocator = allocator,
    };

    // Sequential test: push 0..99, then pop and verify LIFO order.
    const N = 100;
    var i: usize = 0;
    while (i < N) : (i += 1) {
        const node = try stack.push(allocator, i);
        // Node is retained by the stack; no immediate retire.
        _ = node;
    }

    i = N;
    while (i > 0) : (i -= 1) {
        const node_opt = stack.pop();
        std.debug.assert(node_opt != null);
        const node = node_opt.?;
        std.debug.assert(node.value == i - 1);
        reclaimer.retire(&reclaimer, node);
    }

    // Stack should now be empty.
    std.debug.assert(stack.pop() == null);

    // Concurrent test: multiple threads push values.
    const THREAD_COUNT = 4;
    const PER_THREAD = 250;
    var threads: [THREAD_COUNT]std.Thread = undefined;
    var wg = std.Thread.WaitGroup.init();

    // Spawn threads.
    var t: usize = 0;
    while (t < THREAD_COUNT) : (t += 1) {
        wg.add(1);
        threads[t] = try std.Thread.spawn(.{}, struct {
            fn run(arg: *std.Thread.Arg) void {
                const self = @ptrCast(*struct {
                    stack: *core.Stack,
                    allocator: *std.mem.Allocator,
                    start: usize,
                    count: usize,
                }, arg);
                var j: usize = 0;
                while (j < self.count) : (j += 1) {
                    const value = self.start + j;
                    const node = self.stack.push(self.allocator, value) catch {
                        std.debug.panic("allocation failed in thread");
                    };
                    _ = node;
                }
                wg.done();
            }
        }.run, &.{ .stack = &stack, .allocator = allocator, .start = t * PER_THREAD, .count = PER_THREAD });
    }

    // Wait for all push threads to finish.
    wg.wait();

    // Pop all elements and verify that each expected value appears exactly once.
    var seen = std.AutoHashMap(usize, void).init(allocator);
    defer seen.deinit();

    while (true) {
        const node_opt = stack.pop();
        if (node_opt == null) break;
        const node = node_opt.?;
        // Record the value.
        const inserted = try seen.put(node.value, {});
        std.debug.assert(!inserted); // should be first insertion.
        reclaimer.retire(&reclaimer, node);
    }

    // Verify count.
    std.debug.assert(seen.count() == THREAD_COUNT * PER_THREAD);

    // Verify that all expected values are present.
    var expected: usize = 0;
    while (expected < THREAD_COUNT * PER_THREAD) : (expected += 1) {
        std.debug.assert(seen.contains(expected));
    }

    // Clean up threads.
    for (threads) |thr| {
        thr.join();
    }

    // All tests passed.
    std.debug.print("All tests passed.\n", .{});
}
