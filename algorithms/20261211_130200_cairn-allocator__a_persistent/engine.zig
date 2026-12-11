const std = @import("std");
const types = @import("types");

const BlockHeader = types.BlockHeader;
const Allocator = types.Allocator;

pub const HeaderSize = @sizeOf(BlockHeader);

pub const AllocError = error{OutOfMemory};

pub fn init(allocator: *Allocator, pool: []u8) void {
    allocator.pool = pool;
    allocator.free_list_head_offset = 0;
    // Initialize a single free block covering the entire pool
    var header = getHeader(allocator, 0);
    header.* = BlockHeader{ .size = pool.len, .next_offset = 0 };
}

fn getHeader(allocator: *Allocator, offset: usize) *BlockHeader {
    std.debug.assert(offset < allocator.pool.len);
    std.debug.assert(offset + HeaderSize <= allocator.pool.len);
    const ptr = @intToPtr(*BlockHeader, @ptrToInt(allocator.pool.ptr) + offset);
    return ptr;
}

fn alignUp(value: usize, align: usize) usize {
    std.debug.assert(std.math.isPowerOfTwo(align));
    return (value + align - 1) & ~(align - 1);
}

pub fn alloc(allocator: *Allocator, size: usize, align: u29) AllocError![]u8 {
    std.debug.assert(size > 0);
    std.debug.assert(std.math.isPowerOfTwo(align));

    var prev_offset: usize = 0;
    var curr_offset: usize = allocator.free_list_head_offset;

    while (curr_offset != 0) {
        var header = getHeader(allocator, curr_offset);
        const block_start = curr_offset;
        const block_size = header.size;

        // Compute aligned header offset
        const data_start_candidate = block_start + HeaderSize;
        const aligned_data_start = alignUp(data_start_candidate, align);
        const header_offset = aligned_data_start - HeaderSize;
        const padding = header_offset - block_start;
        const used_size = padding + size;

        if (block_size >= used_size) {
            // Found a suitable block
            const remaining = block_size - used_size;
            if (remaining >= HeaderSize + 1) {
                // Split the block
                const new_free_offset = header_offset + size;
                const new_free_size = remaining;

                var new_free_header = getHeader(allocator, new_free_offset);
                new_free_header.* = BlockHeader{ .size = new_free_size, .next_offset = header.next_offset };

                header.* = BlockHeader{ .size = used_size, .next_offset = 0 };

                if (prev_offset == 0) {
                    allocator.free_list_head_offset = new_free_offset;
                } else {
                    var prev_header = getHeader(allocator, prev_offset);
                    prev_header.next_offset = new_free_offset;
                }
            } else {
                // Allocate entire block
                if (prev_offset == 0) {
                    allocator.free_list_head_offset = header.next_offset;
                } else {
                    var prev_header = getHeader(allocator, prev_offset);
                    prev_header.next_offset = header.next_offset;
                }
                header.* = BlockHeader{ .size = used_size, .next_offset = 0 };
            }

            // Return user slice
            return allocator.pool[header_offset + HeaderSize .. header_offset + HeaderSize + size];
        }

        prev_offset = curr_offset;
        curr_offset = header.next_offset;
    }

    return AllocError.OutOfMemory;
}

pub fn dealloc(allocator: *Allocator, ptr: []u8) void {
    const data_ptr_int = @ptrToInt(ptr.ptr);
    const pool_start_int = @ptrToInt(allocator.pool.ptr);
    std.debug.assert(data_ptr_int >= pool_start_int + HeaderSize);
    std.debug.assert(data_ptr_int < pool_start_int + allocator.pool.len);
    const header_offset = data_ptr_int - pool_start_int - HeaderSize;
    std.debug.assert(header_offset < allocator.pool.len);
    std.debug.assert(header_offset + HeaderSize <= allocator.pool.len);

    var header = getHeader(allocator, header_offset);

    // Insert into free list sorted by address
    var prev_offset: usize = 0;
    var curr_offset: usize = allocator.free_list_head_offset;
    while (curr_offset != 0 and curr_offset < header_offset) {
        prev_offset = curr_offset;
        var curr_header = getHeader(allocator, curr_offset);
        curr_offset = curr_header.next_offset;
    }

    header.next_offset = curr_offset;
    if (prev_offset == 0) {
        allocator.free_list_head_offset = header_offset;
    } else {
        var prev_header = getHeader(allocator, prev_offset);
        prev_header.next_offset = header_offset;
    }

    // Coalesce with previous block if adjacent
    if (prev_offset != 0) {
        var prev_header = getHeader(allocator, prev_offset);
        const prev_end = prev_offset + prev_header.size;
        if (prev_end == header_offset) {
            prev_header.size += header.size;
            prev_header.next_offset = header.next_offset;
            header = prev_header;
        }
    }

    // Coalesce with next block if adjacent
    if (header.next_offset != 0) {
        var next_header = getHeader(allocator, header.next_offset);
        const header_end = header_offset + header.size;
        if (header_end == header.next_offset) {
            header.size += next_header.size;
            header.next_offset = next_header.next_offset;
        }
    }
}
