const std = @import("std");

pub const AllocationError = error{
    OutOfMemory,
    InvalidFree,
};

pub const Block = struct {
    start: usize,
    size: usize,
    allocated: bool,
};

pub const MemoryAllocator = struct {
    pool: []u8,
    blocks: std.ArrayList(Block),

    pub fn init(allocator: *std.mem.Allocator, pool: []u8) !MemoryAllocator {
        var blist = try std.ArrayList(Block).init(allocator);
        // start with a single free block covering the whole pool
        try blist.append(Block{
            .start = 0,
            .size = pool.len,
            .allocated = false,
        });
        return MemoryAllocator{
            .pool = pool,
            .blocks = blist,
        };
    }

    // Find first free block with sufficient size, split if needed
    pub fn allocate(self: *MemoryAllocator, size: usize) AllocationError!usize {
        if (size == 0) return AllocationError.OutOfMemory;
        for (self.blocks.items) |*blk, idx| {
            if (!blk.allocated and blk.size >= size) {
                const alloc_start = blk.start;
                if (blk.size == size) {
                    blk.allocated = true;
                } else {
                    // split block
                    const remaining = blk.size - size;
                    blk.size = size;
                    blk.allocated = true;
                    const new_block = Block{
                        .start = alloc_start + size,
                        .size = remaining,
                        .allocated = false,
                    };
                    try self.blocks.insert(idx + 1, new_block);
                }
                return alloc_start;
            }
        }
        return AllocationError.OutOfMemory;
    }

    // Mark block as free and coalesce neighbours
    pub fn free(self: *MemoryAllocator, offset: usize) AllocationError!void {
        var idx_opt: ?usize = null;
        for (self.blocks.items) |*blk, i| {
            if (blk.start == offset) {
                if (!blk.allocated) return AllocationError.InvalidFree;
                blk.allocated = false;
                idx_opt = i;
                break;
            }
        }
        const idx = idx_opt orelse return AllocationError.InvalidFree;

        // Coalesce with previous block if free
        if (idx > 0) {
            const prev = &self.blocks.items[idx - 1];
            if (!prev.allocated) {
                prev.size += self.blocks.items[idx].size;
                _ = self.blocks.swapRemove(idx);
                // adjust idx to previous block for possible next coalesce
                idx_opt = idx - 1;
            }
        }

        // Coalesce with next block if free
        const cur_idx = idx_opt orelse idx;
        if (cur_idx + 1 < self.blocks.items.len) {
            const cur = &self.blocks.items[cur_idx];
            const next = &self.blocks.items[cur_idx + 1];
            if (!next.allocated) {
                cur.size += next.size;
                _ = self.blocks.swapRemove(cur_idx + 1);
            }
        }
    }

    // Compact allocated blocks towards the beginning of the pool.
    // `workers` indicates how many logical workers the algorithm should distribute work across.
    pub fn compact(self: *MemoryAllocator, workers: usize) !void {
        // Gather allocated blocks in order
        var allocated: []Block = try self.collectAllocated();
        const total_alloc = allocated.len;
        if (total_alloc == 0) {
            // everything is free; ensure single free block
            self.blocks.clearRetainingCapacity();
            try self.blocks.append(Block{
                .start = 0,
                .size = self.pool.len,
                .allocated = false,
            });
            return;
        }

        // Compute prefix sums of sizes to know new starts
        var prefix = try std.ArrayList(usize).initCapacity(self.blocks.allocator, total_alloc);
        defer prefix.deinit();
        var sum: usize = 0;
        for (allocated) |blk| {
            try prefix.append(sum);
            sum += blk.size;
        }

        // Distribute work across workers (logical, sequential)
        const per = (total_alloc + workers - 1) / workers;
        var w: usize = 0;
        while (w < workers) : (w += 1) {
            const start_idx = w * per;
            if (start_idx >= total_alloc) break;
            const end_idx = std.math.min(start_idx + per, total_alloc);
            for (start_idx..end_idx) |i| {
                const new_start = prefix.items[i];
                // Update the original block in self.blocks
                const old_start = allocated[i].start;
                // Find the block with old_start
                for (self.blocks.items) |*blk| {
                    if (blk.start == old_start and blk.allocated) {
                        blk.start = new_start;
                        break;
                    }
                }
            }
        }

        // After moving, rebuild block list: all allocated blocks sorted, then one free block
        self.blocks.clearRetainingCapacity();
        // Insert allocated blocks in order of new start
        for (allocated) |blk| {
            const new_start = blk.start; // already updated
            try self.blocks.append(Block{
                .start = new_start,
                .size = blk.size,
                .allocated = true,
            });
        }
        // Append trailing free block if any space remains
        const used = sum;
        if (used < self.pool.len) {
            try self.blocks.append(Block{
                .start = used,
                .size = self.pool.len - used,
                .allocated = false,
            });
        }
    }

    // Helper: collect allocated blocks into a temporary slice (sorted by original start)
    fn collectAllocated(self: *MemoryAllocator) ![]Block {
        var list = try std.ArrayList(Block).initCapacity(self.blocks.allocator, self.blocks.items.len);
        defer list.deinit();
        for (self.blocks.items) |blk| {
            if (blk.allocated) {
                try list.append(blk);
            }
        }
        // Sort by start to preserve order (should already be ordered)
        std.sort.sort(Block, list.items, struct {
            fn lessThan(_: void, a: Block, b: Block) bool {
                return a.start < b.start;
            }
        }.lessThan, {});
        // Transfer ownership to caller (caller will copy)
        const result = try self.blocks.allocator.alloc(Block, list.items.len);
        std.mem.copy(Block, result, list.items);
        return result;
    }
};
