const std = @import("std");
const types = @import("types.zig");
const engine = @import("engine.zig");

pub fn main() !void {
    var scheduler = engine.Scheduler.init();

    // Create a set of 20 tasks with distinct IDs.
    const total_tasks = 20;
    var produced: usize = 0;
    while (produced < total_tasks) : (produced += 1) {
        const task = types.Task{ .id = produced };
        // Feed all tasks to core 0.
        const ok = scheduler.submit(0, task);
        std.debug.assert(ok); // capacity is sufficient for this test.
    }

    // Simulate execution on two logical cores.
    var processed: [total_tasks]bool = [_]bool{false} ** total_tasks;
    var steps: usize = 0;
    while (true) {
        var progress = false;
        // Core 0 step
        if (scheduler.step(0)) |task| {
            std.debug.assert(!processed[task.id]); // no duplicate processing
            processed[task.id] = true;
            progress = true;
        }
        // Core 1 step
        if (scheduler.step(1)) |task| {
            std.debug.assert(!processed[task.id]);
            processed[task.id] = true;
            progress = true;
        }
        steps += 1;
        if (!progress) {
            // No core made progress; queue must be empty.
            break;
        }
    }

    // Verify all tasks have been processed exactly once.
    var i: usize = 0;
    while (i < total_tasks) : (i += 1) {
        std.debug.assert(processed[i]);
    }

    // Verify scheduler reports zero remaining tasks.
    std.debug.assert(scheduler.remaining() == 0);

    // Edge‑case tests ---------------------------------------------------------

    // 1. Popping from an empty deque returns null.
    var empty_deque = types.Deque(types.Task, 2).init(); // capacity = 4
    std.debug.assert(empty_deque.popBottom(&empty_deque) == null);
    std.debug.assert(empty_deque.stealTop(&empty_deque) == null);

    // 2. Fill a deque to capacity and ensure pushBottom fails on overflow.
    var small_deque = types.Deque(types.Task, 2).init(); // capacity = 4
    var j: usize = 0;
    while (j < 4) : (j += 1) {
        const ok = small_deque.pushBottom(&small_deque, types.Task{ .id = j });
        std.debug.assert(ok);
    }
    // Next push should fail.
    std.debug.assert(!small_deque.pushBottom(&small_deque, types.Task{ .id = 99 }));

    // 3. Steal from a non‑empty deque.
    const stolen = small_deque.stealTop(&small_deque);
    std.debug.assert(stolen != null);
    std.debug.assert(stolen.?.id == 0); // first inserted element

    // Clean exit.
    std.debug.print("All assertions passed after {d} steps.\n", .{steps});
}
