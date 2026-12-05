const std = @import("std");

pub fn Page(comptime T: type, comptime capacity: usize) type {
    return struct {
        rows: []std.atomic.Atomic(T),

        pub fn init(allocator: *std.mem.Allocator) !*Page {
            const slice = try allocator.alloc(std.atomic.Atomic(T), capacity);
            // Initialize each atomic cell to zero (or default value of T)
            var i: usize = 0;
            while (i < capacity) : (i += 1) {
                slice[i] = std.atomic.Atomic(T).init(@as(T, 0));
            }
            const self = try allocator.create(Page);
            self.* = Page{
                .rows = slice,
            };
            return self;
        }

        pub fn deinit(self: *Page, allocator: *std.mem.Allocator) void {
            allocator.free(self.rows);
            allocator.destroy(self);
        }

        pub fn len(self: *const Page) usize {
            return capacity;
        }

        pub fn load(self: *const Page, idx: usize) T {
            std.debug.assert(idx < capacity);
            return self.rows[idx].load(.Acquire);
        }

        pub fn store(self: *Page, idx: usize, value: T) void {
            std.debug.assert(idx < capacity);
            self.rows[idx].store(value, .Release);
        }

        pub fn compareAndSwap(self: *Page, idx: usize, expected: T, desired: T) bool {
            std.debug.assert(idx < capacity);
            const result = self.rows[idx].compareExchange(
                expected,
                desired,
                .AcqRel,
                .Acquire,
            );
            return result == .Success;
        }

        pub fn update(self: *Page, idx: usize, comptime F: type, f: F) void
            where F: fn (old: T) T
        {
            std.debug.assert(idx < capacity);
            while (true) {
                const old = self.load(idx);
                const new = f(old);
                if (self.compareAndSwap(idx, old, new)) break;
            }
        }
    };
}

pub fn PageTable(comptime T: type, comptime capacity: usize) type {
    return struct {
        ptr: std.atomic.Atomic(*Page(T, capacity)),

        pub fn init(initial: *Page(T, capacity)) PageTable {
            return PageTable{
                .ptr = std.atomic.Atomic(*Page(T, capacity)).init(initial),
            };
        }

        pub fn get(self: *const PageTable) *Page(T, capacity) {
            return self.ptr.load(.Acquire);
        }

        pub fn replace(self: *PageTable, new: *Page(T, capacity)) void {
            _ = self.ptr.swap(new, .AcqRel);
        }
    };
}
