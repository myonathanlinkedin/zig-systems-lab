const std = @import("std");
const types = @import("types");

pub const TransactionFn = fn (
    allocator: *std.mem.Allocator,
    old_head: ?*types.Node,
) anyerror! ?*types.Node;

/// Initialise an empty list.
pub fn initList() types.List {
    return types.List.init();
}

/// Push a value to the front of the list using a lock‑free CAS loop.
pub fn pushFront(
    list: *types.List,
    allocator: *std.mem.Allocator,
    value: i32,
) anyerror!void {
    const node = try allocator.create(types.Node);
    node.* = types.Node.init(value, null);

    while (true) {
        const old_head = list.head.load(.SeqCst);
        node.next.store(old_head, .SeqCst);
        const observed = list.head.compareExchange(old_head, node, .SeqCst, .SeqCst);
        if (observed == old_head) break; // success
    }
}

/// Pop the front element; returns null if the list is empty.
pub fn popFront(
    list: *types.List,
    allocator: *std.mem.Allocator,
) anyerror!?i32 {
    while (true) {
        const old_head = list.head.load(.SeqCst);
        if (old_head == null) return null;

        const next = old_head.?.next.load(.SeqCst);
        const observed = list.head.compareExchange(old_head, next, .SeqCst, .SeqCst);
        if (observed == old_head) {
            const value = old_head.?.value;
            allocator.destroy(old_head.?);
            return value;
        }
        // else: another thread interfered; retry
    }
}

/// Free an entire list starting from `head`. Used after a successful transaction.
fn freeList(
    head: ?*types.Node,
    allocator: *std.mem.Allocator,
) void {
    var cur = head;
    while (cur) |node| {
        const nxt = node.next.load(.SeqCst);
        allocator.destroy(node);
        cur = nxt;
    }
}

/// Execute a lock‑free transaction that atomically replaces the list head.
/// The transaction closure receives the current head and must return a new head
/// (or `null` to abort). On success the previous list is reclaimed.
pub fn transact(
    list: *types.List,
    allocator: *std.mem.Allocator,
    txn: TransactionFn,
) anyerror!void {
    while (true) {
        const old_head = list.head.load(.SeqCst);
        const new_head = try txn(allocator, old_head);
        if (new_head == null) {
            // Transaction signalled abort.
            return;
        }
        const observed = list.head.compareExchange(old_head, new_head, .SeqCst, .SeqCst);
        if (observed == old_head) {
            // Success – reclaim the old list.
            freeList(old_head, allocator);
            return;
        }
        // else: head changed concurrently; retry.
    }
}
