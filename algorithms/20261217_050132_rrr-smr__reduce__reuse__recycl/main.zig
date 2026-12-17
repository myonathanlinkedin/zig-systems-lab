const std = @import("std");
const core = @import("core.zig");

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer std.debug.assert(!gpa.deinit());

    var stack = core.Stack.init(&gpa.allocator);
    const N = 100;

    // Push N values
    var i: usize = 0;
    while (i < N) : (i += 1) {
        try stack.push(i);
    }

    // Pop and verify LIFO order
    i = N;
    while (i > 0) : (i -= 1) {
        const v = stack.pop() orelse std.debug.panic("pop returned null");
        std.debug.assert(v == i - 1);
    }

    // Stack should now be empty
    std.debug.assert(stack.pop() == null);

    // Verify that nodes have been recycled
    const free_before = stack.freeListSize();
    std.debug.assert(free_before == N);

    // Push again to test reuse
    i = 0;
    while (i < N) : (i += 1) {
        try stack.push(i * 2);
    }

    // Pop again and verify values
    i = N;
    while (i > 0) : (i -= 1) {
        const v = stack.pop() orelse std.debug.panic("pop returned null");
        std.debug.assert(v == (i - 1) * 2);
    }

    // Ensure free list size is unchanged (all nodes reused)
    const free_after = stack.freeListSize();
    std.debug.assert(free_after == N);

    // Simple stress test: interleaved push/pop
    const ops = 1000;
    i = 0;
    while (i < ops) : (i += 1) {
        try stack.push(i);
        const v = stack.pop() orelse std.debug.panic("pop returned null");
        std.debug.assert(v == i);
    }

    // Final sanity check: stack empty and free list unchanged
    std.debug.assert(stack.pop() == null);
    std.debug.assert(stack.freeListSize() == N);
}
