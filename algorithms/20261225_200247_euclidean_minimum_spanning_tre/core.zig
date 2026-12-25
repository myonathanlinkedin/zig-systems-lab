const std = @import("std");

pub const Point3 = struct {
    x: f64,
    y: f64,
    z: f64,
};

fn dist2(a: Point3, b: Point3) f64 {
    const dx = a.x - b.x;
    const dy = a.y - b.y;
    const dz = a.z - b.z;
    return dx * dx + dy * dy + dz * dz;
}

pub const Edge = struct {
    u: usize,
    v: usize,
    weight: f64,
};

pub const UnionFind = struct {
    parent: []usize,
    rank: []u8,

    pub fn init(allocator: *std.mem.Allocator, n: usize) !UnionFind {
        var parent = try allocator.alloc(usize, n);
        var rank = try allocator.alloc(u8, n);
        for (parent) |*p, i| p.* = i;
        for (rank) |*r| r.* = 0;
        return UnionFind{ .parent = parent, .rank = rank };
    }

    pub fn deinit(self: *UnionFind, allocator: *std.mem.Allocator) void {
        allocator.free(self.parent);
        allocator.free(self.rank);
    }

    pub fn find(self: *UnionFind, x: usize) usize {
        var p = self.parent[x];
        if (p != x) {
            self.parent[x] = self.find(p);
        }
        return self.parent[x];
    }

    pub fn union(self: *UnionFind, a: usize, b: usize) bool {
        var ra = self.find(a);
        var rb = self.find(b);
        if (ra == rb) return false;
        if (self.rank[ra] < self.rank[rb]) {
            self.parent[ra] = rb;
        } else if (self.rank[ra] > self.rank[rb]) {
            self.parent[rb] = ra;
        } else {
            self.parent[rb] = ra;
            self.rank[ra] += 1;
        }
        return true;
    }
};

const KDNode = struct {
    point: usize,
    left: ?*KDNode,
    right: ?*KDNode,
    axis: u8,
};

fn buildKDTree(
    allocator: *std.mem.Allocator,
    points: []const Point3,
    indices: []usize,
    depth: usize,
) !?*KDNode {
    if (indices.len == 0) return null;
    const axis = @intCast(u8, depth % 3);
    // sort indices by selected axis
    const cmp = struct {
        fn less(a: usize, b: usize, ctx: *const struct { points: []const Point3, axis: u8 }) bool {
            const pa = ctx.points[a];
            const pb = ctx.points[b];
            return switch (ctx.axis) {
                0 => pa.x < pb.x,
                1 => pa.y < pb.y,
                else => pa.z < pb.z,
            };
        }
    }.less;
    const ctx = struct { points = points, axis = axis };
    std.sort.sort(usize, indices, &ctx, cmp);
    const median = indices.len / 2;
    const medianIdx = indices[median];
    const leftSlice = indices[0..median];
    const rightSlice = indices[median + 1 ..];
    const node = try allocator.create(KDNode);
    node.* = KDNode{
        .point = medianIdx,
        .left = try buildKDTree(allocator, points, leftSlice, depth + 1),
        .right = try buildKDTree(allocator, points, rightSlice, depth + 1),
        .axis = axis,
    };
    return node;
}

fn nearestSearch(
    node: ?*KDNode,
    points: []const Point3,
    targetIdx: usize,
    uf: *UnionFind,
    bestIdx: *usize,
    bestDist2: *f64,
) void {
    if (node == null) return;
    const n = node.?;
    const pIdx = n.point;
    if (pIdx != targetIdx and uf.find(pIdx) != uf.find(targetIdx)) {
        const d2 = dist2(points[pIdx], points[targetIdx]);
        if (d2 < *bestDist2) {
            *bestDist2 = d2;
            *bestIdx = pIdx;
        }
    }
    const axis = n.axis;
    const target = points[targetIdx];
    const splitVal = switch (axis) {
        0 => target.x,
        1 => target.y,
        else => target.z,
    };
    const pointVal = switch (axis) {
        0 => points[pIdx].x,
        1 => points[pIdx].y,
        else => points[pIdx].z,
    };
    const first = if (splitVal < pointVal) n.left else n.right;
    const second = if (splitVal < pointVal) n.right else n.left;
    nearestSearch(first, points, targetIdx, uf, bestIdx, bestDist2);
    const diff = splitVal - pointVal;
    const diff2 = diff * diff;
    if (diff2 < *bestDist2) {
        nearestSearch(second, points, targetIdx, uf, bestIdx, bestDist2);
    }
}

// Public API ---------------------------------------------------------

pub fn emst(
    allocator: *std.mem.Allocator,
    points: []const Point3,
) ![]Edge {
    const n = points.len;
    if (n < 2) return &[_]Edge{};
    // Build kd-tree
    var indices = try allocator.alloc(usize, n);
    defer allocator.free(indices);
    for (indices) |*i, idx| i.* = idx;
    const root = try buildKDTree(allocator, points, indices, 0);
    defer std.debug.assert(root != null); // root always non-null for n>=2
    // Union-Find
    var uf = try UnionFind.init(allocator, n);
    defer uf.deinit(allocator);
    var mst = try allocator.alloc(Edge, n - 1);
    var mstCount: usize = 0;
    var components = n;
    // Borůvka loop
    while (components > 1) : (components = components - mstCount) {
        // best edge per component root
        var bestEdge = try allocator.alloc(?Edge, n);
        defer allocator.free(bestEdge);
        for (bestEdge) |*e| e.* = null;
        // For each point, find nearest neighbor in different component
        for (points) |_, i| {
            var bestIdx: usize = 0;
            var bestDist2: f64 = std.math.inf_f64;
            nearestSearch(root, points, i, &uf, &bestIdx, &bestDist2);
            if (bestDist2 == std.math.inf_f64) continue; // isolated (should not happen)
            const uRoot = uf.find(i);
            const vRoot = uf.find(bestIdx);
            if (uRoot == vRoot) continue;
            const edge = Edge{
                .u = i,
                .v = bestIdx,
                .weight = @sqrt(bestDist2),
            };
            const cur = bestEdge[uRoot];
            if (cur == null or edge.weight < cur.?.weight) {
                bestEdge[uRoot] = edge;
            }
        }
        // Add selected edges
        mstCount = 0;
        for (bestEdge) |opt| {
            if (opt) |e| {
                if (uf.union(e.u, e.v)) {
                    mst[mstCount] = e;
                    mstCount += 1;
                }
            }
        }
        if (mstCount == 0) break; // safety
    }
    // Trim to actual size
    const result = try allocator.alloc(Edge, mstCount);
    std.mem.copy(Edge, result, mst[0..mstCount]);
    allocator.free(mst);
    return result;
}
