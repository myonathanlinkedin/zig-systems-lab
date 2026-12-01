const std = @import("std");

pub const Color = enum {
    Red,
    Black,
};

pub const Node = struct {
    key: i32,
    value: i32,
    color: Color,
    left: ?*Node = null,
    right: ?*Node = null,
    parent: ?*Node = null,
};

pub const RBTree = struct {
    allocator: *std.mem.Allocator,
    root: ?*Node = null,

    pub fn init(allocator: *std.mem.Allocator) RBTree {
        return RBTree{
            .allocator = allocator,
            .root = null,
        };
    }
};
