const std = @import("std");
const core = @import("core.zig");

test "UnrollPlanner selects maximal feasible factor" {
    const planner = core.UnrollPlanner{
        .max_regs = 16,
        .per_iter_regs = 3,
        .overhead_regs = 2,
        .max_factor = 8,
    };
    const best = planner.plan();
    // 3*4 + 2 = 14 ≤ 16, 3*5 + 2 = 17 > 16 → best = 4
    std.debug.assert(best == 4);
}

test "UnrollPlanner falls back to factor 1 when nothing else fits" {
    const planner = core.UnrollPlanner{
        .max_regs = 5,
        .per_iter_regs = 4,
        .overhead_regs = 2,
        .max_factor = 8,
    };
    const best = planner.plan();
    // 4*1 + 2 = 6 > 5, so even factor 1 exceeds limit → we still return 1 (conservative)
    std.debug.assert(best == 1);
}

test "unrollLoop processes all elements with factor 3" {
    var data = [_]u32{ 1, 2, 3, 4, 5, 6, 7 };
    var sum: u32 = 0;
    const op = fn (ptr: *u32) void {
        sum += ptr.*;
    };
    core.unrollLoop(u32, &data, 3, op);
    // Sum of 1..7 = 28
    std.debug.assert(sum == 28);
}

test "unrollLoop works with factor 1 (no unrolling)" {
    var data = [_]u8{ 10, 20, 30 };
    var product: u8 = 1;
    const op = fn (ptr: *u8) void {
        product = @as(u8, @intCast(product * ptr.*));
    };
    core.unrollLoop(u8, &data, 1, op);
    // 1*10*20*30 = 60 (mod 256)
    std.debug.assert(product == 60);
}

pub fn main() !void {
    // Simple runtime sanity checks using std.debug.assert.
    const planner = core.UnrollPlanner{
        .max_regs = 12,
        .per_iter_regs = 2,
        .overhead_regs = 1,
        .max_factor = 5,
    };
    const best = planner.plan();
    std.debug.assert(best == 5); // 2*5+1 = 11 ≤ 12

    var vec = [_]i32{ -1, -2, -3, -4 };
    var acc: i32 = 0;
    const op = fn (p: *i32) void {
        acc += p.*;
    };
    core.unrollLoop(i32, &vec, 2, op);
    // Sum = -10
    std.debug.assert(acc == -10);
}
