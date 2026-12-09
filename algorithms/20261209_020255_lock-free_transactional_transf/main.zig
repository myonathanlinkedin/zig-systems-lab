const std = @import("std");
const types = @import("types");
const engine = @import("engine");

pub fn main() !void {
    var allocator = std.heap.page_allocator;

    // --------------------------------------------------------------------
    // 1️⃣ Build a list [1, 2, 3] inside a single transaction.
    // --------------------------------------------------------------------
    var list = engine.initList();

    try engine.transact(&list, &allocator, struct {
        fn txn(
            alloc: *std.mem.Allocator,
            _: ?*types.Node,
        ) anyerror! ?*types.Node {
            // Build the list in reverse order so the final order is 1→2→3.
            const values = [_]i32{ 3, 2, 1 };
            var head: ?*types.Node = null;
            for (values) |v| {
                const node = try alloc.create(types.Node);
                node.* = types.Node.init(v, head);
                head = node;
            }
            return head;
        }
    }.txn);

    // Verify contents.
    {
        var cur = list.head.load(.SeqCst);
        var idx: usize = 0;
        const expected = [_]i32{ 1, 2, 3 };
        while (cur) |node| {
            std.debug.assert(node.value == expected[idx]);
            idx += 1;
            cur = node.next.load(.SeqCst);
        }
        std.debug.assert(idx == expected.len);
    }

    // --------------------------------------------------------------------
    // 2️⃣ Transactionally delete the node with value 2.
    // --------------------------------------------------------------------
    try engine.transact(&list, &allocator, struct {
        fn txn(
            alloc: *std.mem.Allocator,
            old_head: ?*types.Node,
        ) anyerror! ?*types.Node {
            var cur = old_head;
            var new_head: ?*types.Node = null;
            var tail: ?*types.Node = null;

            while (cur) |node| {
                const nxt = node.next.load(.SeqCst);
                if (node.value == 2) {
                    // Skip this node (it will be reclaimed by the transaction driver).
                    cur = nxt;
                    continue;
                }

                // Clone the node.
                const copy = try alloc.create(types.Node);
                copy.* = types.Node.init(node.value, null);

                if (new_head == null) {
                    new_head = copy;
                } else {
                    tail.?.next.store(copy, .SeqCst);
                }
                tail = copy;
                cur = nxt;
            }
            return new_head;
        }
    }.txn);

    // Verify list is now [1, 3].
    {
        var cur = list.head.load(.SeqCst);
        var idx: usize = 0;
        const expected = [_]i32{ 1, 3 };
        while (cur) |node| {
            std.debug.assert(node.value == expected[idx]);
            idx += 1;
            cur = node.next.load(.SeqCst);
        }
        std.debug.assert(idx == expected.len);
    }

    // --------------------------------------------------------------------
    // 3️⃣ Additional sanity checks: pushFront, popFront, and final cleanup.
    // --------------------------------------------------------------------
    try engine.pushFront(&list, &allocator, 42);
    const popped = try engine.popFront(&list, &allocator);
    std.debug.assert(popped.? == 42);

    // Drain the remaining nodes.
    while (true) {
        const v = try engine.popFront(&list, &allocator);
        if (v) |_| {} else break;
    }

    // At this point the list must be empty.
    std.debug.assert(list.head.load(.SeqCst) == null);
}
