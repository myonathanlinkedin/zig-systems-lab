const std = @import("std");

pub const error = error{
    InvalidVertex,
    NoSolution,
};

pub const Graph = struct {
    allocator: *std.mem.Allocator,
    n: usize,
    adj: [][]bool,
    removed: []bool,

    pub fn init(allocator: *std.mem.Allocator, n: usize) !Graph {
        var adj = try allocator.alloc([]bool, n);
        var i: usize = 0;
        while (i < n) : (i += 1) {
            adj[i] = try allocator.alloc(bool, n);
            var j: usize = 0;
            while (j < n) : (j += 1) {
                adj[i][j] = false;
            }
        }
        var removed = try allocator.alloc(bool, n);
        var k: usize = 0;
        while (k < n) : (k += 1) {
            removed[k] = false;
        }
        return Graph{
            .allocator = allocator,
            .n = n,
            .adj = adj,
            .removed = removed,
        };
    }

    pub fn deinit(self: *Graph) void {
        var i: usize = 0;
        while (i < self.n) : (i += 1) {
            self.allocator.free(self.adj[i]);
        }
        self.allocator.free(self.adj);
        self.allocator.free(self.removed);
    }

    pub fn addEdge(self: *Graph, u: usize, v: usize) !void {
        if (u >= self.n or v >= self.n or u == v) return error.InvalidVertex;
        self.adj[u][v] = true;
        self.adj[v][u] = true;
    }

    pub fn degree(self: *Graph, v: usize) usize {
        var deg: usize = 0;
        var i: usize = 0;
        while (i < self.n) : (i += 1) {
            if (!self.removed[i] and self.adj[v][i]) deg += 1;
        }
        return deg;
    }

    pub fn isIsolated(self: *Graph, v: usize) bool {
        return self.degree(v) == 0;
    }

    pub fn areTwins(self: *Graph, u: usize, v: usize) bool {
        if (self.removed[u] or self.removed[v]) return false;
        var i: usize = 0;
        while (i < self.n) : (i += 1) {
            if (i == u or i == v) {
                if (self.adj[u][i] != false or self.adj[v][i] != false) return false;
                continue;
            }
            if (self.adj[u][i] != self.adj[v][i]) return false;
        }
        return true;
    }

    pub fn markRemoved(self: *Graph, v: usize) void {
        self.removed[v] = true;
    }

    pub fn activeVertices(self: *Graph) ![]usize {
        var list = std.ArrayList(usize).init(self.allocator);
        var i: usize = 0;
        while (i < self.n) : (i += 1) {
            if (!self.removed[i]) {
                try list.append(i);
            }
        }
        return list.toOwnedSlice();
    }
};

pub fn kernelize(g: *Graph, k: *usize) !void {
    // Rule 1: delete isolated vertices
    var changed = true;
    while (changed) {
        changed = false;
        var i: usize = 0;
        while (i < g.n) : (i += 1) {
            if (!g.removed[i] and g.isIsolated(i)) {
                g.markRemoved(i);
                changed = true;
            }
        }
    }

    // Rule 2: merge (remove) twin vertices
    var i: usize = 0;
    while (i < g.n) : (i += 1) {
        if (g.removed[i]) continue;
        var j: usize = i + 1;
        while (j < g.n) : (j += 1) {
            if (g.removed[j]) continue;
            if (g.areTwins(i, j)) {
                g.markRemoved(j);
            }
        }
    }

    // Rule 3: degree bound for interval editing
    var v: usize = 0;
    while (v < g.n) : (v += 1) {
        if (g.removed[v]) continue;
        const deg = g.degree(v);
        if (deg > 2 * (*k)) {
            const needed = deg - 2 * (*k);
            if (needed > *k) {
                return error.NoSolution;
            }
            *k -= needed;
            var removedEdges: usize = 0;
            for (0..g.n) |u| {
                if (removedEdges >= needed) break;
                if (g.removed[u] or !g.adj[v][u]) continue;
                g.adj[v][u] = false;
                g.adj[u][v] = false;
                removedEdges += 1;
            }
        }
    }
}
