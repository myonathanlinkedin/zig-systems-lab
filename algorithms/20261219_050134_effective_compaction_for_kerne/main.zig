const std = @import("std");
const core = @import("core.zig");

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer std.debug.assert(!gpa.deinit());

    const allocator = &gpa.allocator;

    // Create a fixed-size memory pool (e.g., 1024 bytes)
    var pool = try allocator.alloc(u8, 1024);
    defer allocator.free(pool);

    // Initialize allocator
    var mem = try core.MemoryAllocator.init(allocator, pool);
    defer mem.blocks.deinit();

    // ---------- Test 1: Simple allocation and free ----------
    const a1 = try mem.allocate(128);
    std.debug.assert(a1 == 0);
    const a2 = try mem.allocate(256);
    std.debug.assert(a2 == 128);
    try mem.free(a1);
    // After free, blocks should coalesce into a free block of size 128 at start
    std.debug.assert(mem.blocks.items.len == 2);
    std.debug.assert(!mem.blocks.items[0].allocated);
    std.debug.assert(mem.blocks.items[0].size == 128);
    std.debug.assert(mem.blocks.items[1].allocated);
    std.debug.assert(mem.blocks.items[1].size == 256);
    std.debug.assert(mem.blocks.items[1].start == 128);

    // ---------- Test 2: Fragmentation and compaction ----------
    const a3 = try mem.allocate(64); // occupies start 0..64 after previous free
    std.debug.assert(a3 == 0);
    const a4 = try mem.allocate(32); // occupies 64..96
    std.debug.assert(a4 == 64);
    // Free middle block to create fragmentation
    try mem.free(a2); // free block at 128..384
    // At this point we have: [alloc 0..64][alloc 64..96][free 96..128][free 128..384][free 384..1024]
    // Compact with 2 workers
    try mem.compact(2);
    // After compaction, allocated blocks should be contiguous at start: sizes 64,32,256
    std.debug.assert(mem.blocks.items.len == 2);
    const blk0 = mem.blocks.items[0];
    const blk1 = mem.blocks.items[1];
    std.debug.assert(blk0.allocated and blk0.start == 0 and blk0.size == 64);
    std.debug.assert(blk1.allocated and blk1.start == 64 and blk1.size == 32);
    // The free block should start at 96 and cover the rest
    const free_blk = mem.blocks.items[2];
    std.debug.assert(!free_blk.allocated);
    std.debug.assert(free_blk.start == 96);
    std.debug.assert(free_blk.size == 1024 - 96);

    // ---------- Test 3: Edge cases ----------
    // Allocate entire remaining memory
    const remaining = free_blk.size;
    const a5 = try mem.allocate(remaining);
    std.debug.assert(a5 == 96);
    // No space left; next allocation should fail
    const fail = mem.allocate(1);
    std.debug.assert(fail == core.AllocationError.OutOfMemory);
    // Free all and compact with many workers
    try mem.free(a3);
    try mem.free(a4);
    try mem.free(a5);
    try mem.compact(10);
    // After freeing all, there should be a single free block covering whole pool
    std.debug.assert(mem.blocks.items.len == 1);
    std.debug.assert(!mem.blocks.items[0].allocated);
    std.debug.assert(mem.blocks.items[0].size == 1024);
    std.debug.assert(mem.blocks.items[0].start == 0);

    // ---------- Test 4: Invalid free ----------
    const invalid = mem.free(9999);
    std.debug.assert(invalid == core.AllocationError.InvalidFree);

    // All tests passed
    std.debug.print("All tests passed.\n", .{});
}
