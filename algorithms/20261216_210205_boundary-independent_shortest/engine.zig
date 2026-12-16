const std = @import("std");
const types = @import("types.zig");
const Gradient = types.Gradient;
const Grid = types.Grid;
const NodeDist = types.NodeDist;
const NodeDistComparator = types.NodeDistComparator;

/// Computes the shortest path tree from `source` on a 4‑connected grid.
/// Returns an array `parent` where `parent[v]` is the predecessor of `v`
/// on the shortest path from `source`.  The caller owns the returned
/// array and must free it with the same allocator.
pub fn computeShortestPathTree(grid: *const Grid, source: usize, allocator: std.mem.Allocator) ![]usize {
    const total = grid.width * grid.height;
    var dist = try allocator.alloc(f32, total);
    defer allocator.free(dist);
    var parent = try allocator.alloc(usize, total);
    defer allocator.free(parent);
    var visited = try allocator.alloc(bool, total);
    defer allocator.free(visited);

    for (dist) |*d| d.* = std.math.inf(f32);
    for (visited) |*v| v.* = false;
    dist[source] = 0.0;
    parent[source] = source;

    var heap = std.heap.BinHeap(NodeDist, NodeDistComparator).init(allocator);
    defer heap.deinit();

    try heap.push(NodeDist{ .idx = source, .dist = 0.0 });

    while (heap.pop()) |current| {
        const u = current.idx;
        if (visited[u]) continue;
        visited[u] = true;

        const ux = u % grid.width;
        const uy = u / grid.width;

        const dirs = [_]struct { dx: isize, dy: isize }{
            .{ .dx = 1, .dy = 0 },
            .{ .dx = -1, .dy = 0 },
            .{ .dx = 0, .dy = 1 },
            .{ .dx = 0, .dy = -1 },
        };

        for (dirs) |dir| {
            const nx = @intCast(isize, ux) + dir.dx;
            const ny = @intCast(isize, uy) + dir.dy;
            if (nx < 0 or ny < 0 or nx >= grid.width or ny >= grid.height) continue;
            const v = @intCast(usize, ny * grid.width + nx);
            if (visited[v]) continue;
            const newDist = dist[u] + 1.0;
            if (newDist < dist[v]) {
                dist[v] = newDist;
                parent[v] = u;
                try heap.push(NodeDist{ .idx = v, .dist = newDist });
            }
        }
    }

    // Copy parent to a new array to return
    var result = try allocator.alloc(usize, total);
    @memcpy(result, parent);
    return result;
}

/// Integrates the gradient field along the shortest path tree
/// returned by `computeShortestPathTree`.  The pressure at the
/// `source` node is set to `sourcePressure`.  The function returns
/// an array of pressure values indexed the same way as the grid.
pub fn integratePressure(
    grid: *const Grid,
    parent: []const usize,
    source: usize,
    sourcePressure: f32,
    allocator: std.mem.Allocator,
) ![]f32 {
    const total = grid.width * grid.height;
    var pressure = try allocator.alloc(f32, total);

    // Compute distances from source using the parent tree
    var dist = try allocator.alloc(f32, total);
    defer allocator.free(dist);
    for (dist) |*d| d.* = std.math.inf(f32);
    dist[source] = 0.0;

    var queue = std.ArrayList(usize).init(allocator);
    defer queue.deinit();
    try queue.append(source);
    while (queue.items.len > 0) {
        const u = queue.removeLast();
        const ux = u % grid.width;
        const uy = u / grid.width;
        const dirs = [_]struct { dx: isize, dy: isize }{
            .{ .dx = 1, .dy = 0 },
            .{ .dx = -1, .dy = 0 },
            .{ .dx = 0, .dy = 1 },
            .{ .dx = 0, .dy = -1 },
        };
        for (dirs) |dir| {
            const nx = @intCast(isize, ux) + dir.dx;
            const ny = @intCast(isize, uy) + dir.dy;
            if (nx < 0 or ny < 0 or nx >= grid.width or ny >= grid.height) continue;
            const v = @intCast(usize, ny * grid.width + nx);
            if (parent[v] == u) {
                dist[v] = dist[u] + 1.0;
                try queue.append(v);
            }
        }
    }

    // Sort nodes by distance
    var nodes = try allocator.alloc(usize, total);
    defer allocator.free(nodes);
    for (nodes) |*n, i| n.* = i;
    std.mem.sort(usize, nodes, struct {
        fn lessThan(a: usize, b: usize) bool {
            return dist[a] < dist[b];
        }
    }.lessThan);

    pressure[source] = sourcePressure;
    for (nodes) |n| {
        if (n == source) continue;
        const p = parent[n];
        const px = p % grid.width;
        const py = p / grid.width;
        const dx = @intCast(isize, (n % grid.width) - px);
        const dy = @intCast(isize, (n / grid.width) - py);
        const grad = grid.get(px, py);
        const delta = grad.x * @floatFromInt(dx) + grad.y * @floatFromInt(dy);
        pressure[n] = pressure[p] + delta;
    }

    return pressure;
}
