const std = @import("std");
const atomic = std.atomic;

const PoolSize = 1024;

pub const Stack = struct {
    const Node = struct {
        value: i32,
        next: *Node,
    };

    head: atomic.AtomicPtr(*Node),
    free: atomic.AtomicPtr(*Node),
    pool: [PoolSize]Node,

    pub fn init() Stack {
        var s: Stack = undefined;
        // Link pool nodes into free list
        for (s.pool) |*node, i| {
            node.next = if (i + 1 < PoolSize) &s.pool[i + 1] else null;
        }
        s.free = atomic.AtomicPtr(*Node).init(&s.pool[0]);
        s.head = atomic.AtomicPtr(*Node).init(null);
        return s;
    }

    pub fn push(self: *Stack, val: i32) bool {
        var node: *Node = null;
        while (true) {
            node = self.free.load(.SeqCst);
            if (node == null) return false; // no free nodes
            const next_free = node.next;
            const res = self.free.compareExchange(node, next_free, .SeqCst, .SeqCst);
            if (res == .Ok) break;
        }
        node.value = val;
        while (true) {
            const head = self.head.load(.SeqCst);
            node.next = head;
            const res = self.head.compareExchange(head, node, .SeqCst, .SeqCst);
            if (res == .Ok) return true;
        }
    }

    pub fn pop(self: *Stack) ?i32 {
        while (true) {
            const head = self.head.load(.SeqCst);
            if (head == null) return null;
            const next = head.next;
            const res = self.head.compareExchange(head, next, .SeqCst, .SeqCst);
            if (res == .Ok) {
                const val = head.value;
                // return node to free list
                while (true) {
                    const free_head = self.free.load(.SeqCst);
                    head.next = free_head;
                    const res2 = self.free.compareExchange(free_head, head, .SeqCst, .SeqCst);
                    if (res2 == .Ok) break;
                }
                return val;
            }
        }
    }
};
