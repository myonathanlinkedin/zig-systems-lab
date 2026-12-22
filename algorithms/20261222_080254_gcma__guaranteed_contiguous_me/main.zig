const std = @import("std");
const types = @import("types.zig");
const engine = @import("engine.zig");

pub fn main() !void {
    const assert = std.debug.assert;
    const testing = std.testing;

    // Create a 1 KiB buffer for the allocator.
    var backing: [1024]u8 = undefined;
    const gcma = engine.GCMA.create(&backing);

    // Simple allocation test.
    var a = try gcma.alloc(128, 1);
    assert(a.len == 128);
    // Fill with pattern.
    for (a) |*byte, idx| {
        byte.* = @intCast(u8, idx);
    }

    // Allocate another block.
    var b = try gcma.alloc(256, 1);
    assert(b.len == 256);
    // Ensure they are distinct and contiguous (b starts after a).
    const a_end = @ptrToInt(a.ptr) + a.len;
    const b_start = @ptrToInt(b.ptr);
    assert(b_start >= a_end);

    // Free first block and allocate a smaller one.
    try gcma.free(a);
    var c = try gcma.alloc(64, 1);
    assert(c.len == 64);
    // c should reuse the space freed by a (or be before b).
    const c_start = @ptrToInt(c.ptr);
    assert(c_start == a.ptr[0..].ptr or c_start < b_start);

    // Exhaust buffer to trigger OutOfMemory.
    var remaining = 1024 - (c.len + b.len);
    var d = try gcma.alloc(remaining, 1);
    assert(d.len == remaining);
    // Next allocation must fail.
    const fail = gcma.alloc(1, 1);
    if (fail) |_| {
        // Should not succeed.
        assert(false);
    } else |err| {
        assert(err == types.AllocError.OutOfMemory);
    }

    // Free everything and ensure allocator can reuse all memory.
    try gcma.free(b);
    try gcma.free(c);
    try gcma.free(d);
    // After full free, allocate whole buffer again.
    var e = try gcma.alloc(1024, 1);
    assert(e.len == 1024);
    try gcma.free(e);

    // Alignment test: allocate with 16-byte alignment.
    var f = try gcma.alloc(32, 16);
    const f_addr = @ptrToInt(f.ptr);
    assert(f_addr % 16 == 0);
    try gcma.free(f);

    // All tests passed.
    std.log.info("All GCMA tests passed.", .{});
    return;
}
