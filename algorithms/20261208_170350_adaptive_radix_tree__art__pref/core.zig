const std = @import("std");

pub const Node = struct {
    prefix: []const u8,
    children: [256]?*Node,
    value: ?usize,
    parent: ?*Node,
    is_leaf: bool,

    pub fn init(prefix: []const u8, is_leaf: bool) Node {
        var children: [256]?*Node = undefined;
        for (&children) |*c| c = null;
        return .{
            .prefix = prefix,
            .children = children,
            .value = null,
            .parent = null,
            .is_leaf = is_leaf,
        };
    }
};

pub const Art = struct {
    root: ?*Node,
    allocator: std.mem.Allocator,
    size: usize,

    pub fn init(allocator: std.mem.Allocator) Art {
        return .{ .root = null, .allocator = allocator, .size = 0 };
    }

    pub fn deinit(self: *Art) void {
        if (self.root) |r| self.freeNode(r);
        self.root = null;
        self.size = 0;
    }

    fn freeNode(self: *Art, node: *Node) void {
        for (node.children) |c| {
            if (c) |child| self.freeNode(child);
        }
        self.allocator.free(node.prefix);
        self.allocator.destroy(node);
    }

    fn allocNode(self: *Art, prefix: []const u8, is_leaf: bool) !*Node {
        const p = try self.allocator.dupe(u8, prefix);
        const n = try self.allocator.create(Node);
        n.* = Node.init(p, is_leaf);
        return n;
    }

    pub fn insert(self: *Art, key: []const u8, value: usize) !void {
        if (self.root == null) {
            const r = try self.allocNode(key, true);
            r.value = value;
            self.root = r;
            self.size += 1;
            return;
        }
        var cur = self.root.?;
        var i: usize = 0;
        while (i < key.len) : (i += 1) {
            if (i < cur.prefix.len and cur.prefix[i] == key[i]) continue;
            if (i == cur.prefix.len) {
                if (cur.is_leaf) {
                    cur.value = value;
                    return;
                }
                const c = key[i];
                if (cur.children[c]) |child| {
                    cur = child;
                    i = 0;
                    continue;
                } else {
                    const n = try self.allocNode(key[i..], true);
                    n.value = value;
                    n.parent = &cur;
                    cur.children[c] = n;
                    self.size += 1;
                    return;
                }
            }
            const j = self.commonPrefixLen(cur.prefix[i..], key[i..]);
            const split = i + j;
            const new_prefix = cur.prefix[i + j ..];
            const new_node = try self.allocNode(new_prefix, cur.is_leaf);
            new_node.value = cur.value;
            for (cur.children) |c| {
                if (c) |child| {
                    child.parent = new_node;
                    new_node.children[child - cur.children.ptr] = child;
                }
            }
            cur.prefix = cur.prefix[0..split];
            cur.is_leaf = false;
            cur.value = null;
            const c = key[split];
            if (split == key.len) {
                cur.value = value;
                cur.is_leaf = true;
                new_node.parent = &cur;
                cur.children[c] = new_node;
            } else {
                const leaf = try self.allocNode(key[split..], true);
                leaf.value = value;
                leaf.parent = &cur;
                cur.children[c] = leaf;
                new_node.parent = &cur;
                cur.children[c] = new_node;
                self.size += 1;
            }
            return;
        }
        if (cur.is_leaf) cur.value = value;
    }

    pub fn get(self: *const Art, key: []const u8) ?usize {
        var cur = self.root orelse return null;
        var i: usize = 0;
        while (i < key.len) : (i += 1) {
            if (i < cur.prefix.len and cur.prefix[i] == key[i]) continue;
            if (i == cur.prefix.len) {
                if (cur.is_leaf) {
                    if (i == key.len) return cur.value;
                    return null;
                }
                const c = key[i];
                if (cur.children[c]) |child| {
                    cur = child;
                    i = 0;
                    continue;
                }
                return null;
            }
            return null;
        }
        if (cur.is_leaf) return cur.value;
        return null;
    }

    pub fn remove(self: *Art, key: []const u8) bool {
        var cur = self.root orelse return false;
        var i: usize = 0;
        while (i < key.len) : (i += 1) {
            if (i < cur.prefix.len and cur.prefix[i] == key[i]) continue;
            if (i == cur.prefix.len) {
                if (cur.is_leaf) {
                    if (i == key.len) {
                        cur.value = null;
                        self.size -= 1;
                        return true;
                    }
                    return false;
                }
                const c = key[i];
                if (cur.children[c]) |child| {
                    cur = child;
                    i = 0;
                    continue;
                }
                return false;
            }
            return false;
        }
        if (cur.is_leaf) {
            cur.value = null;
            self.size -= 1;
            return true;
        }
        return false;
    }

    fn commonPrefixLen(a: []const u8, b: []const u8) usize {
        const n = @min(a.len, b.len);
        var i: usize = 0;
        while (i < n and a[i] == b[i]) i += 1;
        return i;
    }
};
