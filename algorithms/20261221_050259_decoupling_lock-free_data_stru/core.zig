const std = @import("std");
const atomic = std.atomic;

pub const Node = struct {
    value: i32,
    next: *Node,
};

pub const Reclaimer = struct {
    allocator: std.mem.Allocator,
    head: *Node,

    pub fn init(allocator: std.mem.Allocator) Reclaimer {
        return Reclaimer{ .allocator = allocator, .head = null };
    }

    pub fn add(self: *Reclaimer, node: *Node) void {
        while (true) {
            const old_head = self.head;
            node.next = old_head;
            if (atomic.compareAndSwap(*Node, &self.head, old_head, node, .seq_cst, .seq_cst)) {
                break;
            }
        }
    }

    pub fn reclaimAll(self: *Reclaimer) void {
        var node = self.head;
        while (node != null) {
            const next = node.next;
            self.allocator.destroy(node);
            node = next;
        }
        self.head = null;
    }
};

pub const Stack = struct {
    allocator: std.mem.Allocator,
    head: *Node,
    reclaimer: Reclaimer,

    pub fn init(allocator: std.mem.Allocator) Stack {
        return Stack{
            .allocator = allocator,
            .head = null,
            .reclaimer = Reclaimer.init(allocator),
        };
    }

    pub fn push(self: *Stack, val: i32) void {
        var node = self.allocator.create(Node) catch unreachable;
        node.* = Node{ .value = val, .next = null };
        while (true) {
            const old_head = atomic.load(*Node, &self.head, .seq_cst);
            node.next = old_head;
            if (atomic.compareAndSwap(*Node, &self.head, old_head, node, .seq_cst, .seq_cst)) {
                break;
            }
        }
    }

    pub fn pop(self: *Stack) ?i32 {
        while (true) {
            const old_head = atomic.load(*Node, &self.head, .seq_cst);
            if (old_head == null) return null;
            const next = old_head.next;
            if (atomic.compareAndSwap(*Node, &self.head, old_head, next, .seq_cst, .seq_cst)) {
                const val = old_head.value;
                self.reclaimer.add(old_head);
                return val;
            }
        }
    }

    pub fn reclaimAll(self: *Stack) void {
        self.reclaimer.reclaimAll();
    }
};
