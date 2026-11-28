const std = @import("std");

pub fn SPSCQueue(comptime T: type, comptime capacity: usize) type {
    // Capacity must be a power of two for efficient masking.
    if (!std.math.isPowerOfTwo(capacity)) {
        @compileError("SPSCQueue capacity must be a power of two");
    }

    return struct {
        const Self = @This();
        const Mask = capacity - 1;

        buffer: [capacity]?T,
        head: std.atomic.AtomicUsize,
        tail: std.atomic.AtomicUsize,

        pub fn init() Self {
            var self: Self = undefined;
            // Zero‑initialize the optional slots (null = zero bits).
            self.buffer = [_]?T{null} ** capacity;
            self.head = std.atomic.AtomicUsize.init(0);
            self.tail = std.atomic.AtomicUsize.init(0);
            return self;
        }

        /// Enqueue a value. Returns `true` on success, `false` if the queue is full.
        pub fn enqueue(self: *Self, value: T) bool {
            const tail = self.tail.load(.Relaxed);
            const next = (tail + 1) & Mask;
            // If next == head, the buffer is full.
            if (next == self.head.load(.Acquire)) {
                return false;
            }
            self.buffer[tail] = value;
            // Release stores make the write to `buffer` visible before the new tail.
            self.tail.store(next, .Release);
            return true;
        }

        /// Dequeue a value. Returns `null` if the queue is empty.
        pub fn dequeue(self: *Self) ?T {
            const head = self.head.load(.Relaxed);
            // Empty when head == tail.
            if (head == self.tail.load(.Acquire)) {
                return null;
            }
            const value = self.buffer[head];
            // Clear the slot (optional, helps debugging).
            self.buffer[head] = null;
            const next = (head + 1) & Mask;
            // Release stores make the slot clear visible before the new head.
            self.head.store(next, .Release);
            return value;
        }

        /// Returns the number of elements currently stored (non‑atomic, for debugging).
        pub fn len(self: *Self) usize {
            const h = self.head.load(.Relaxed);
            const t = self.tail.load(.Relaxed);
            return (t + capacity - h) & Mask;
        }
    };
}
