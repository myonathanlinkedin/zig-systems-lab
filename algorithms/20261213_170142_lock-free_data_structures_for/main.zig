const std = @import("std");
const core = @import("core.zig");

pub fn main() !void {
    var stack = core.Stack.init();

    // Test empty pop
    std.debug.assert(stack.pop() == null);

    // Test single push/pop
    std.debug.assert(stack.push(42));
    std.debug.assert(stack.pop() == 42);
    std.debug.assert(stack.pop() == null);

    // Test multiple pushes
    const N = 100;
    for (0..N) |i| {
        std.debug.assert(stack.push(@intCast(i)));
    }
    for (0..N) |i| {
        const val = stack.pop();
        std.debug.assert(val != null);
        std.debug.assert(val.? == @intCast(N - 1 - i));
    }
    std.debug.assert(stack.pop() == null);

    // Test free list exhaustion
    var exhausted = true;
    for (0..core.PoolSize) |i| {
        if (!stack.push(@intCast(i))) {
            exhausted = false;
            break;
        }
    }
    std.debug.assert(exhausted);
    // Next push should fail
    std.debug.assert(!stack.push(999));

    // Clean up by popping all
    for (0..core.PoolSize) |i| {
        const val = stack.pop();
        std.debug.assert(val != null);
    }
    std.debug.assert(stack.pop() == null);
}
