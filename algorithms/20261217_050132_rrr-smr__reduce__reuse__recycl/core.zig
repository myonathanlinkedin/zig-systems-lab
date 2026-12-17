const std = @import("std");

pub const Node = struct {
    value: usize,
    next: ?*Node,
};

/// A lock‑free stack with node recycling (RRR‑SMR style).
pub const Stack = struct {
    const TagBits = 16;
    const PtrMask: usize = (usize.max >> TagBits) << TagBits;
    const TagMask: usize = (1 << TagBits) - 1;

    allocator: *std.mem.Allocator,
    head: std.atomic.Atomic(usize), // encoded (ptr | tag)
    free_list: std.atomic.Atomic(usize), // encoded (ptr | tag)

    /// Encode a pointer and a tag into a single usize.
    fn encode(ptr: ?*Node, tag: usize) usize {
        const p = if (ptr) |p| @intFromPtr(p) else 0;
        return (p & PtrMask) | (tag & TagMask);
    }

    /// Decode a usize into a pointer and a tag.
    fn decode(encoded: usize) struct { ptr: ?*Node, tag: usize } {
        const p = encoded & PtrMask;
        const t = encoded & TagMask;
        return .{ .ptr = if (p == 0) null else @ptrFromInt(p), .tag = t };
    }

    /// Initialise a new stack with the given allocator.
    pub fn init(allocator: *std.mem.Allocator) Stack {
        return Stack{
            .allocator = allocator,
            .head = std.atomic.Atomic(usize).init(encode(null, 0)),
            .free_list = std.atomic.Atomic(usize).init(encode(null, 0)),
        };
    }

    /// Allocate a node, reusing from the free list when possible.
    fn allocNode(self: *Stack, value: usize) !*Node {
        while (true) {
            const old = self.free_list.load(.Acquire);
            const decoded = decode(old);
            const node = decoded.ptr;
            if (node == null) {
                // free list empty – allocate fresh memory
                const new_node = try self.allocator.create(Node);
                new_node.* = Node{ .value = value, .next = null };
                return new_node;
            }
            const next = node.?.next;
            const new_enc = encode(next, decoded.tag +% 1);
            if (self.free_list.cmpxchgStrong(old, new_enc, .AcqRel, .Acquire) == null) {
                // successfully popped from free list
                node.?.value = value;
                node.?.next = null;
                return node.?;
            }
            // else retry
        }
    }

    /// Return a node to the free list for later reuse.
    fn recycleNode(self: *Stack, node: *Node) void {
        while (true) {
            const old = self.free_list.load(.Acquire);
            const decoded = decode(old);
            node.next = decoded.ptr;
            const new_enc = encode(node, decoded.tag +% 1);
            if (self.free_list.cmpxchgStrong(old, new_enc, .AcqRel, .Acquire) == null) {
                return;
            }
        }
    }

    /// Push a value onto the stack.
    pub fn push(self: *Stack, value: usize) !void {
        const node = try self.allocNode(value);
        while (true) {
            const old = self.head.load(.Acquire);
            const decoded = decode(old);
            node.next = decoded.ptr;
            const new_enc = encode(node, decoded.tag +% 1);
            if (self.head.cmpxchgStrong(old, new_enc, .AcqRel, .Acquire) == null) {
                return;
            }
        }
    }

    /// Pop a value from the stack. Returns null if empty.
    pub fn pop(self: *Stack) ?usize {
        while (true) {
            const old = self.head.load(.Acquire);
            const decoded = decode(old);
            const node = decoded.ptr;
            if (node == null) {
                return null;
            }
            const next = node.?.next;
            const new_enc = encode(next, decoded.tag +% 1);
            if (self.head.cmpxchgStrong(old, new_enc, .AcqRel, .Acquire) == null) {
                const val = node.?.value;
                self.recycleNode(node.?);
                return val;
            }
        }
    }

    /// Return the current size of the free list (for testing only).
    pub fn freeListSize(self: *Stack) usize {
        var count: usize = 0;
        var cur = decode(self.free_list.load(.Acquire)).ptr;
        while (cur) |c| {
            count += 1;
            cur = c.next;
        }
        return count;
    }
};
