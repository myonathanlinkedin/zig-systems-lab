const std = @import("std");

pub const KmerCounter = struct {
    capacity: usize,
    keys: []std.atomic.AtomicU64,
    counts: []std.atomic.AtomicUsize,

    /// Initialise a counter with at least `capacity` slots.
    /// The actual capacity is rounded up to the next power‑of‑two.
    pub fn init(allocator: *std.mem.Allocator, capacity: usize) !KmerCounter {
        const cap = std.math.nextPowerOfTwo(usize, capacity);
        const keys = try allocator.alloc(std.atomic.AtomicU64, cap);
        const counts = try allocator.alloc(std.atomic.AtomicUsize, cap);
        // Zero‑initialise atomics.
        for (keys) |*k| k.store(0, .Relaxed);
        for (counts) |*c| c.store(0, .Relaxed);
        return KmerCounter{
            .capacity = cap,
            .keys = keys,
            .counts = counts,
        };
    }

    /// Release allocated memory.
    pub fn deinit(self: *KmerCounter, allocator: *std.mem.Allocator) void {
        allocator.free(self.keys);
        allocator.free(self.counts);
    }

    /// Simple 64‑bit mix, returns a usize hash.
    fn hash(kmer: u64) usize {
        var h = kmer;
        h ^= h >> 33;
        h *%= 0xff51afd7ed558ccd;
        h ^= h >> 33;
        h *%= 0xc4ceb9fe1a85ec53;
        h ^= h >> 33;
        return @intCast(usize, h);
    }

    /// Increment the counter for `kmer` and return the new count.
    /// This operation is lock‑free and safe for concurrent callers.
    pub fn add(self: *KmerCounter, kmer: u64) usize {
        // Zero is reserved as the empty sentinel; callers must avoid kmer == 0.
        std.debug.assert(kmer != 0);
        const cap = self.capacity;
        var idx = self.hash(kmer) & (cap - 1);
        while (true) {
            const key_ptr = &self.keys[idx];
            const cur_key = key_ptr.load(.Acquire);
            if (cur_key == 0) {
                // Attempt to claim the empty slot.
                const result = key_ptr.compareExchange(0, kmer, .AcqRel, .Acquire);
                if (result == .Success) {
                    // First insertion – initialise count to 1.
                    self.counts[idx].store(1, .Release);
                    return 1;
                }
                // Lost the race, retry with the now‑present key.
                continue;
            } else if (cur_key == kmer) {
                // Key matches – atomically increment the counter.
                return self.counts[idx].fetchAdd(1, .AcqRel) + 1;
            } else {
                // Collision – linear probing.
                idx = (idx + 1) & (cap - 1);
            }
        }
    }

    /// Return the current count for `kmer`, or 0 if absent.
    pub fn get(self: *KmerCounter, kmer: u64) usize {
        std.debug.assert(kmer != 0);
        const cap = self.capacity;
        var idx = self.hash(kmer) & (cap - 1);
        while (true) {
            const cur_key = self.keys[idx].load(.Acquire);
            if (cur_key == 0) return 0;
            if (cur_key == kmer) return self.counts[idx].load(.Acquire);
            idx = (idx + 1) & (cap - 1);
        }
    }
};
