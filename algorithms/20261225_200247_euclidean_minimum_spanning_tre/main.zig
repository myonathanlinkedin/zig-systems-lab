const std = @import("std");
const core = @import("core.zig");

pub fn main() !void {
    try test_small_tetrahedron();
    try test_random_vs_bruteforce();
    std.debug.print("All tests passed.\n", .{});
}

// Helper to compute total weight
fn totalWeight(edges: []const core.Edge) f64 {
    var sum: f64 = 0.0;
    for (edges) |e| sum += e.weight;
    return sum;
}

// Brute-force MST using Kruskal (O(n^2 log n)) for verification
fn bruteForceMST(allocator: *std.mem.Allocator, points: []const core.Point3) ![]core.Edge {
    const n = points.len;
    if (n < 2) return &[_]core.Edge{};
    var edges = try allocator.alloc(core.Edge, n * (n - 1) / 2);
    var idx: usize = 0;
    for (points) |_, i| {
        for (points) |_, j| {
            if (j <= i) continue;
            const w = @sqrt(core.dist2(points[i], points[j]));
            edges[idx] = core.Edge{ .u = i, .v = j, .weight = w };
            idx += 1;
        }
    }
    std.sort.sort(core.Edge, edges, {}, struct {
        fn less(a: core.Edge, b: core.Edge) bool {
            return a.weight < b.weight;
        }
    }.less);
    var uf = try core.UnionFind.init(allocator, n);
    defer uf.deinit(allocator);
    var mst = try allocator.alloc(core.Edge, n - 1);
    var count: usize = 0;
    for (edges) |e| {
        if (uf.union(e.u, e.v)) {
            mst[count] = e;
            count += 1;
            if (count == n - 1) break;
        }
    }
    allocator.free(edges);
    const result = try allocator.alloc(core.Edge, count);
    std.mem.copy(core.Edge, result, mst[0..count]);
    allocator.free(mst);
    return result;
}

// Test with a known tetrahedron (4 points forming a regular tetrahedron)
fn test_small_tetrahedron() !void {
    const allocator = std.heap.page_allocator;
    const sqrt2 = @sqrt(2.0);
    const points = [_]core.Point3{
        .{ .x = 0.0, .y = 0.0, .z = 0.0 },
        .{ .x = 1.0, .y = 0.0, .z = 0.0 },
        .{ .x = 0.5, .y = sqrt2 / 2.0, .z = 0.0 },
        .{ .x = 0.5, .y = sqrt2 / 6.0, .z = sqrt2 * std.math.sqrt(2.0/3.0) },
    };
    const mst = try core.emst(allocator, &points);
    defer allocator.free(mst);
    std.debug.assert(mst.len == points.len - 1);
    // Expected total weight for regular tetrahedron edges (3 edges of length 1, 3 of length sqrt(8/3))
    // MST will pick three edges of length 1.
    const expected = 3.0;
    const got = totalWeight(mst);
    std.debug.assert(@abs(got - expected) < 1e-6);
}

// Random points test comparing against brute-force MST for n <= 10
fn test_random_vs_bruteforce() !void {
    const allocator = std.heap.page_allocator;
    var rng = std.rand.DefaultPrng.init(0xdeadbeef);
    const rand = rng.random();
    const n = 9;
    var points = try allocator.alloc(core.Point3, n);
    defer allocator.free(points);
    for (points) |*p| {
        p.* = core.Point3{
            .x = rand.float(f64) * 100.0,
            .y = rand.float(f64) * 100.0,
            .z = rand.float(f64) * 100.0,
        };
    }
    const mst1 = try core.emst(allocator, points);
    defer allocator.free(mst1);
    const mst2 = try bruteForceMST(allocator, points);
    defer allocator.free(mst2);
    std.debug.assert(mst1.len == mst2.len);
    const w1 = totalWeight(mst1);
    const w2 = totalWeight(mst2);
    std.debug.assert(@abs(w1 - w2) < 1e-6);
}
