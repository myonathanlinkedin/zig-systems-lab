const std = @import("std");

pub const AllocError = error{
    OutOfMemory,
    InvalidFree,
};

pub const Block = struct {
    offset: usize,
    size: usize,
};

pub const Allocator = struct {
    // Underlying memory buffer
    buffer: []u8,
    // Simple fixed-size free list
    free_blocks: [MAX_FREE_BLOCKS]Block,
    free_count: usize,

    pub const MAX_FREE_BLOCKS = 64;

    /// Initialize the allocator with a given buffer.
    pub fn init(buf: []u8) Allocator {
        var self = Allocator{
            .buffer = buf,
            .free_blocks = undefined,
            .free_count = 0,
        };
        // Entire buffer is initially free.
        self.free_blocks[0] = Block{ .offset = 0, .size = buf.len };
        self.free_count = 1;
        return self;
    }

    /// Allocate a slice of `size` bytes with `align` alignment.
    pub fn allocate(self: *Allocator, size: usize, align: u29) ![]u8 {
        var i: usize = 0;
        while (i < self.free_count) : (i += 1) {
            const block = self.free_blocks[i];
            // Compute aligned start within this block.
            const aligned_offset = alignUp(block.offset, align);
            const padding = aligned_offset - block.offset;
            if (padding + size > block.size) continue; // Not enough space.

            // Allocation fits.
            const remaining = block.size - (padding + size);
            // Update free block.
            if (padding == 0 and remaining == 0) {
                // Exact fit: remove block.
                self.removeFreeBlock(i);
            } else if (padding == 0) {
                // Allocate from start, shrink block.
                self.free_blocks[i].offset = aligned_offset + size;
                self.free_blocks[i].size = remaining;
            } else if (remaining == 0) {
                // Allocate at end, shrink block size.
                self.free_blocks[i].size = padding;
            } else {
                // Split block into two: before allocation (padding) and after.
                // Keep the leading padding as a free block, adjust current.
                self.free_blocks[i].size = padding;
                // Insert new trailing free block.
                try self.insertFreeBlock(Block{
                    .offset = aligned_offset + size,
                    .size = remaining,
                });
            }

            return self.buffer[aligned_offset .. aligned_offset + size];
        }
        return AllocError.OutOfMemory;
    }

    /// Deallocate a previously allocated slice.
    pub fn deallocate(self: *Allocator, slice: []u8) AllocError!void {
        // Verify slice belongs to buffer.
        const start = @ptrToInt(slice.ptr);
        const buf_start = @ptrToInt(self.buffer.ptr);
        const buf_end = buf_start + self.buffer.len;
        if (start < buf_start or start + slice.len > buf_end) {
            return AllocError.InvalidFree;
        }

        const offset = start - buf_start;
        try self.insertFreeBlock(Block{ .offset = offset, .size = slice.len });
        self.coalesceFreeBlocks();
        return;
    }

    // ---------- internal helpers ----------
    fn alignUp(value: usize, align: u29) usize {
        const mask = @as(usize, align - 1);
        return (value + mask) & ~mask;
    }

    fn removeFreeBlock(self: *Allocator, index: usize) void {
        // Move last block into index position.
        self.free_blocks[index] = self.free_blocks[self.free_count - 1];
        self.free_count -= 1;
    }

    fn insertFreeBlock(self: *Allocator, block: Block) AllocError!void {
        if (self.free_count >= MAX_FREE_BLOCKS) {
            return AllocError.OutOfMemory;
        }
        self.free_blocks[self.free_count] = block;
        self.free_count += 1;
        // Keep list sorted by offset for easier coalescing.
        self.insertionSortFreeBlocks();
    }

    fn insertionSortFreeBlocks(self: *Allocator) void {
        var i: usize = 1;
        while (i < self.free_count) : (i += 1) {
            var j = i;
            while (j > 0 and self.free_blocks[j - 1].offset > self.free_blocks[j].offset) : (j -= 1) {
                const tmp = self.free_blocks[j - 1];
                self.free_blocks[j - 1] = self.free_blocks[j];
                self.free_blocks[j] = tmp;
            }
        }
    }

    fn coalesceFreeBlocks(self: *Allocator) void {
        if (self.free_count < 2) return;
        var i: usize = 0;
        while (i < self.free_count - 1) : (i += 1) {
            const cur = self.free_blocks[i];
            const nxt = self.free_blocks[i + 1];
            if (cur.offset + cur.size == nxt.offset) {
                // Merge nxt into cur.
                self.free_blocks[i].size = cur.size + nxt.size;
                // Remove nxt.
                self.removeFreeBlock(i + 1);
                // Stay at same i to check further merging.
                i -= 1;
            }
        }
    }
};
