const std = @import("std");
const types = @import("types.zig");

pub const GCMA = struct {
    allocator: types.Allocator,

    /// Create a new GCMA instance with the provided buffer.
    pub fn create(buf: []u8) GCMA {
        return GCMA{
            .allocator = types.Allocator.init(buf),
        };
    }

    /// Allocate memory of `size` bytes with `align` alignment.
    pub fn alloc(self: *GCMA, size: usize, align: u29) ![]u8 {
        return self.allocator.allocate(size, align);
    }

    /// Free a previously allocated slice.
    pub fn free(self: *GCMA, slice: []u8) !void {
        return self.allocator.deallocate(slice);
    }
};
