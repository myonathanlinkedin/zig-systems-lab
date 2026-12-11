const std = @import("std");
const types = @import("types");
const engine = @import("engine");

pub fn main() !void {
    const pool_size: usize = 1024;
    var pool: [pool_size]u8 = undefined;
    var allocator = types.Allocator{};
    engine.init(&allocator, pool[0..]);

    // Test 1: Allocate single block
    const block1 = try engine.alloc(&allocator, 100, 8);
    std.debug.assert(block1.len == 100);
    std.debug.assert(@ptrToInt(block1.ptr) % 8 == 0);

    // Test 2: Allocate multiple blocks
    const block2 = try engine.alloc(&allocator, 200, 16);
    const block3 = try engine.alloc(&allocator, 50, 4);
    std.debug.assert(block2.len == 200);
    std.debug.assert(block3.len == 50);

    // Test 3: Deallocate middle block and allocate again
    engine.dealloc(&allocator, block2);
    const block4 = try engine.alloc(&allocator, 180, 16);
    std.debug.assert(block4.len == 180);
    std.debug.assert(@ptrToInt(block4.ptr) % 16 == 0);

    // Test 4: Allocate until out of memory
    var allocated: usize = 0;
    while (true) {
        const res = engine.alloc(&allocator, 10, 8);
        if (res) |blk| {
            allocated += blk.len;
        } else |_| {
            break;
        }
    }
    std.debug.assert(allocated <= pool_size - (block1.len + block3.len + block4.len + engine.HeaderSize * 3));

    // Test 5: Alignment correctness
    const block5 = try engine.alloc(&allocator, 30, 32);
    std.debug.assert(@ptrToInt(block5.ptr)
);

}
