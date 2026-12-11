const std = @import("std");

pub const Task = struct {
    id: usize,
};

pub fn Deque(comptime T: type, comptime capacity_pow2: usize) type {
    // capacity must be a power of two
    const capacity = 1 << capacity_pow2;
    const mask = capacity - 1;

    return struct {
        const Self = @This();

        buffer: [capacity]T,
        head: std.atomic.Atomic(usize) = std.atomic.Atomic(usize).init(0),
        tail: std.atomic.Atomic(usize) = std.atomic.Atomic(usize).init(0),

        pub fn init() Self {
            var self: Self = undefined;
            self.buffer = undefined;
            self.head = std.atomic.Atomic(usize).init(0);
            self.tail = std.atomic.Atomic(usize).init(0);
            return self;
        }

        // Push a task onto the bottom (local core). Returns false if full.
        pub fn pushBottom(self: *Self, item: T) bool {
            const t = self.tail.load(.Relaxed);
            const h = self.head.load(.Acquire);
            if (t - h >= capacity) {
                // full
                return false;
            }
            self.buffer[t & mask] = item;
            // Ensure the store to buffer happens before tail update.
            std.atomic.fence(.Release);
            self.tail.store(t + 1, .Relaxed);
            return true;
        }

        // Pop a task from the bottom (local core). Returns null if empty.
        pub fn popBottom(self: *Self) ?T {
            var t = self.tail.load(.Relaxed);
            if (t == 0) {
                // empty
                return null;
            }
            t -= 1;
            self.tail.store(t, .Relaxed);
            // Full memory barrier to synchronize with possible stealers.
            std.atomic.fence(.SeqCst);
            const h = self.head.load(.Acquire);
            if (h > t) {
                // Queue became empty; restore tail.
                self.tail.store(h, .Relaxed);
                return null;
            }
            const item = self.buffer[t & mask];
            if (h == t) {
                // Last element, need to compete with stealers.
                const success = self.head.compareExchangeStrong(
                    h,
                    h + 1,
                    .AcqRel,
                    .Acquire,
                );
                if (!success) {
                    // Another core stole the last item.
                    self.tail.store(h + 1, .Relaxed);
                    return null;
                }
            }
            return item;
        }

        // Steal a task from the top (remote core). Returns null if empty.
        pub fn stealTop(self: *Self) ?T {
            var h = self.head.load(.Acquire);
            const t = self.tail.load(.Relaxed);
            if (h >= t) {
                // empty
                return null;
            }
            const item = self.buffer[h & mask];
            const success = self.head.compareExchangeStrong(
                h,
                h + 1,
                .AcqRel,
                .Acquire,
            );
            if (!success) {
                // Lost race with another stealer or local pop.
                return null;
            }
            return item;
        }

        // Helper to query current size (non-atomic, for testing only).
        pub fn size(self: *Self) usize {
            const h = self.head.load(.Relaxed);
            const t = self.tail.load(.Relaxed);
            return t - h;
        }
    };
}
