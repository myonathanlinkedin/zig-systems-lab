const std = @import("std");

pub const BlockHeader = struct {
    size: usize,          // Size of the block including this header
    next_offset: usize,   // Offset of the next free block; 0 if none
};

pub const Allocator = struct {
    pool: []u8,                // Memory pool
    free_list_head_offset: usize, // Offset of the first free block; 0 if none
};
