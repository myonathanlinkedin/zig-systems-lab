const std = @import("std");
const core = @import("core.zig");

pub fn main() !void {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();

    var stack = core.Stack.init(arena.allocator());

    // Basic push/pop test
    stack.push(1);
    stack.push(2);
    stack.push(3);

    const v1 = stack.pop() orelse unreachable;
    std.debug.assert(v1 == 3);
    const v2 = stack.pop() orelse unreachable;
    std.debug.assert(v2 == 2);
    const v3 = stack.pop() orelse unreachable;
    std.debug.assert(v3 == 1);
    const v4 = stack.pop();
    std.debug.assert(v4 == null);

    // Reclaim nodes
    stack.reclaimAll();

    // Stress test with many operations
    const N = 1000;
    for (0..N) |i| {
        stack.push(@intCast(i32, i));
    }
    for (0..N) |i| {
        const val = stack.pop() orelse unreachable;
        std.debug.assert(val == @intCast(i32, N - 1 - i));
    }
    std.debug.assert(stack.pop() == null
);

}
