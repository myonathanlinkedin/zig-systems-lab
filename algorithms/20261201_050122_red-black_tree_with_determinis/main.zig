const std = @import("std");
const types = @import("types.zig");
const engine = @import("engine.zig");

pub usingnamespace types;
pub usingnamespace engine;

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer std.debug.assert(gpa.deinit() == .ok);
    const allocator = &gpa.allocator;

    var tree = RBTree.init(allocator);

    // Deterministic test sequence
    const keys = [_]i32{ 10, 20, 30, 15, 25, 5, 1, 6, 14, 16 };
    for (keys) |k, i| {
        try insert(&tree, k, k * 10);
        verify(&tree); // assert invariants after each insertion

        // Verify search correctness for all inserted keys so far
        for (keys[0..i+1]) |searchKey| {
            const node = find(&tree, searchKey) orelse {
                std.debug.assert(false);
                unreachable;
            };
            std.debug.assert(node.value == searchKey * 10);
        }
    }

    // Additional edge cases
    // Insert duplicate key (should replace value, not change structure)
    try insert(&tree, 15, 999);
    const dupNode = find(&tree, 15) orelse {
        std.debug.assert(false);
        unreachable;
    };
    std.debug.assert(dupNode.value == 999);
    verify(&tree);

    // Verify that all keys are present
    for (keys) |k| {
        const n = find(&tree, k) orelse {
            std.debug.assert(false);
            unreachable;
        };
        // For duplicate key 15 we already replaced value
        if (k == 15) {
            std.debug.assert(n.value == 999);
        } else {
            std.debug.assert(n.value == k * 10);
        }
    }

    // Clean up allocated nodes
    // Simple post-order traversal to free nodes
    try freeSubtree(&tree, tree.root);
    tree.root = null;
}

// Post-order free
fn freeSubtree(tree: *RBTree, node: ?*Node) !void {
    if (node) |n| {
        try freeSubtree(tree, n.left);
        try freeSubtree(tree, n.right);
        tree.allocator.destroy(n);
    }
}
