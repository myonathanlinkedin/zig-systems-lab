const std = @import("std");

pub const Node = struct {
    value: i32,
    // Atomic pointer to the next node (may be null)
    next: std.atomic.AtomicPtr(Node),

    pub fn init(value: i32, next: ?*Node) Node {
        return Node{
            .value = value,
            .next = std.atomic.AtomicPtr(Node).init(next),
        };
    }
};

pub const List = struct {
    // Atomic head pointer of the list
    head: std.atomic.AtomicPtr(Node),

    pub fn init() List {
        return List{
            .head = std.atomic.AtomicPtr(Node).init(null),
        };
    }
};
