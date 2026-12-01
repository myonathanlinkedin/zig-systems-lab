const std = @import("std");
const types = @import("types.zig");

pub usingnamespace types;

pub fn leftRotate(tree: *RBTree, x: *Node) void {
    const y = x.right orelse return;
    x.right = y.left;
    if (y.left) |yl| {
        yl.parent = x;
    }
    y.parent = x.parent;
    if (x.parent) |xp| {
        if (xp.left == x) {
            xp.left = y;
        } else {
            xp.right = y;
        }
    } else {
        tree.root = y;
    }
    y.left = x;
    x.parent = y;
}

pub fn rightRotate(tree: *RBTree, y: *Node) void {
    const x = y.left orelse return;
    y.left = x.right;
    if (x.right) |xr| {
        xr.parent = y;
    }
    x.parent = y.parent;
    if (y.parent) |yp| {
        if (yp.left == y) {
            yp.left = x;
        } else {
            yp.right = x;
        }
    } else {
        tree.root = x;
    }
    x.right = y;
    y.parent = x;
}

pub fn insert(tree: *RBTree, key: i32, value: i32) !void {
    // Standard BST insert
    var y: ?*Node = null;
    var x = tree.root;
    while (x) |node| {
        y = node;
        if (key < node.key) {
            x = node.left;
        } else if (key > node.key) {
            x = node.right;
        } else {
            // Duplicate key: replace value and exit
            node.value = value;
            return;
        }
    }

    const newNode = try tree.allocator.create(Node);
    newNode.* = Node{
        .key = key,
        .value = value,
        .color = .Red,
        .left = null,
        .right = null,
        .parent = y,
    };

    if (y) |parent| {
        if (key < parent.key) {
            parent.left = newNode;
        } else {
            parent.right = newNode;
        }
    } else {
        tree.root = newNode;
    }

    try insertFixup(tree, newNode);
}

fn insertFixup(tree: *RBTree, z: *Node) !void {
    var node = z;
    while (node.parent) |p| {
        if (p.color != .Red) break;
        const gp = p.parent orelse break;
        if (gp.left) |leftGrand| {
            if (leftGrand == p) {
                // p is left child
                const y = gp.right;
                if (y) |uncle| {
                    if (uncle.color == .Red) {
                        // Case 1
                        p.color = .Black;
                        uncle.color = .Black;
                        gp.color = .Red;
                        node = gp;
                        continue;
                    }
                }
                // Cases 2 & 3
                if (node == p.right) {
                    // Case 2
                    node = p;
                    leftRotate(tree, node);
                }
                // Case 3
                p.color = .Black;
                gp.color = .Red;
                rightRotate(tree, gp);
            } else {
                // p is right child (mirror)
                const y = gp.left;
                if (y) |uncle| {
                    if (uncle.color == .Red) {
                        // Mirror Case 1
                        p.color = .Black;
                        uncle.color = .Black;
                        gp.color = .Red;
                        node = gp;
                        continue;
                    }
                }
                if (node == p.left) {
                    // Mirror Case 2
                    node = p;
                    rightRotate(tree, node);
                }
                // Mirror Case 3
                p.color = .Black;
                gp.color = .Red;
                leftRotate(tree, gp);
            }
        } else {
            // gp.left is null, treat as mirror case where p is right child
            // This situation only occurs when gp.right == p
            // Mirror logic identical to above branch
            const y = gp.left;
            if (y) |uncle| {
                if (uncle.color == .Red) {
                    p.color = .Black;
                    uncle.color = .Black;
                    gp.color = .Red;
                    node = gp;
                    continue;
                }
            }
            if (node == p.left) {
                node = p;
                rightRotate(tree, node);
            }
            p.color = .Black;
            gp.color = .Red;
            leftRotate(tree, gp);
        }
    }
    if (tree.root) |r| {
        r.color = .Black;
    }
}

pub fn find(tree: *RBTree, key: i32) ?*Node {
    var x = tree.root;
    while (x) |node| {
        if (key == node.key) return node;
        if (key < node.key) {
            x = node.left;
        } else {
            x = node.right;
        }
    }
    return null;
}

// Verification of Red-Black properties
pub fn verify(tree: *RBTree) void {
    // Property 2: root is black
    if (tree.root) |r| {
        std.debug.assert(r.color == .Black);
    }

    // Property 4: no two consecutive reds, Property 5: same black-height
    const _ = verifyNode(tree.root, 0, null);
}

// Returns black-height of subtree; asserts properties recursively
fn verifyNode(node: ?*Node, blackCount: usize, expectedBlackCount: ?usize) usize {
    var bh = blackCount;
    if (node) |n| {
        // Property 4: red node cannot have red children
        if (n.color == .Red) {
            if (n.left) |l| {
                std.debug.assert(l.color == .Black);
            }
            if (n.right) |r| {
                std.debug.assert(r.color == .Black);
            }
        }
        // Increment black count for black nodes
        if (n.color == .Black) {
            bh += 1;
        }
        const leftBH = verifyNode(n.left, bh, expectedBlackCount);
        const rightBH = verifyNode(n.right, bh, expectedBlackCount);
        // Both subtrees must have same black-height
        std.debug.assert(leftBH == rightBH);
        return leftBH;
    } else {
        // Nil leaf reached: black-height must be consistent
        if (expectedBlackCount) |exp| {
            std.debug.assert(bh == exp);
        } else {
            // First leaf encountered sets the expected black-height
            // This value will be propagated upward via return
        }
        return bh;
    }
}
