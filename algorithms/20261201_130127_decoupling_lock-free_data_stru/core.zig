const std = @import("std");

pub const Node = struct {
    value: usize,
    next: ?*Node,
};

pub const Stack = struct {
    // Atomic head pointer; null means empty.
    head: std.atomic.Atomic(?*Node),

    /// Initialize an empty stack.
    pub fn init() Stack {
        return Stack{
            .head = std.atomic.Atomic(?*Node).init(null),
        };
    }

    /// Push a value onto the stack.
    /// Returns the allocated node so the caller may manage its lifetime.
    pub fn push(self: *Stack, allocator: *std.mem.Allocator, value: usize) !*Node {
        // Allocate a new node.
        var node = try allocator.create(Node);
        node.* = Node{
            .value = value,
            .next = null,
        };

        // CAS loop to insert at head.
        while (true) {
            const old_head = self.head.load(.Acquire);
            node.next = old_head;
            // Attempt to replace head with our node.
            const result = self.head.compareExchange(
                old_head,
                node,
                .AcqRel,
                .Acquire,
            );
            if (result) |new_head| {
                // CAS succeeded.
                break;
            }
            // CAS failed; retry.
        }
        return node;
    }

    /// Pop a node from the stack.
    /// Returns null if the stack is empty.
    /// The returned node is *not* freed; the caller must retire it.
    pub fn pop(self: *Stack) ?*Node {
        while (true) {
            const old_head = self.head.load(.Acquire);
            if (old_head == null) {
                return null;
            }
            const next = old_head.?.next;
            const result = self.head.compareExchange(
                old_head,
                next,
                .AcqRel,
                .Acquire,
            );
            if (result) |new_head| {
                // Successful pop.
                return old_head;
            }
            // CAS failed; retry.
        }
    }
};

pub const SimpleReclaimer = struct {
    allocator: *std.mem.Allocator,

    /// Retire a node by immediately freeing it.
    pub fn retire(self: *SimpleReclaimer, node: *Node) void {
        self.allocator.destroy(node);
    }
};
