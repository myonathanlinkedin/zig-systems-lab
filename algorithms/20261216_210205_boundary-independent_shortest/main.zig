const std = @import("std");
const types = @import("types.zig");
const engine = @import("engine.zig");
const Gradient = types.Gradient;
const Grid = types.Grid;

fn approxEqual(a: f32, b: f32, eps: f32) bool {
    return std.math.fabs(a - b) <= eps;
}

pub fn main() !void {
    const allocator = std.heap.page_allocator;

    // Test 1: Linear pressure field p(x,y) = x + y
    {
        const width = 3;
        const height = 3;
        const total = width * height;
        var data = try allocator.alloc(Gradient, total);
        defer allocator.free(data);
        for (data) |*g, idx| {
            const x = idx % width;
            const y = idx / width;
            g.* = Gradient{ .x = 1.0, .y = 1.0 };
        }
        var grid = Grid{ .width = width, .height = height, .data = data };
        const source = 0; // (0,0)
        const parent = try engine.computeShortestPathTree(&grid, source, allocator);
        defer allocator.free(parent);
        const pressure = try engine.integratePressure(&grid, parent, source, 0.0, allocator);
        defer allocator.free(pressure);

        for (pressure) |p, idx| {
            const x = idx % width;
            const y = idx / width;
            const expected = @floatFromInt(x) + @floatFromInt(y);
            std.debug.assert(approxEqual(p, expected, 1e-5));
        }
    }

    // Test 2: Quadratic pressure field p(x,y) = x^2 + y^2
    {
        const width = 4;
        const height = 2;
        const total = width * height;
        var data = try allocator.alloc(Gradient, total);
        defer allocator.free(data);
        for (data) |*g, idx| {
            const x = idx % width;
            const y = idx / width;
            g.* = Gradient{ .x = 2.0 * @floatFromInt(x), .y = 2.0 * @floatFromInt(y) };
        }
        var grid = Grid{ .width = width, .height = height, .data = data };
        const source = 0; // (0,0)
        const parent = try engine.computeShortestPathTree(&grid, source, allocator);
        defer allocator.free(parent);
        const pressure = try engine.integratePressure(&grid, parent, source, 0.0, allocator);
        defer allocator.free(pressure);

        for (pressure) |p, idx| {
            const x = idx % width;
            const y = idx / width;
            const expected = @floatFromInt(x) * @floatFromInt(x) + @floatFromInt(y) * @floatFromInt(y);
            std.debug.assert(approxEqual(p, expected, 1e-5));
        }
    }

    // Test 3: Verify parent tree distances equal Manhattan distance
    {
        const width = 5;
        const height = 5;
        const total = width * height;
        var data = try allocator.alloc(Gradient, total);
        defer allocator.free(data);
        for (data) |*g, _| g.* = Gradient{ .x = 0.0, .y = 0.0 };
        var grid = Grid{ .width = width, .height = height, .data = data };
        const source = 12; // center (2,2)
        const parent = try engine.computeShortestPathTree(&grid, source, allocator);
        defer allocator.free(parent);

        // Compute distances via parent tree
        var dist = try allocator.alloc(f32, total);
        defer allocator.free(dist);
        for (dist) |*d| d.* = std.math.inf(f32);
        dist[source] = 0.0;
        var queue = std.ArrayList(usize).init(allocator);
        defer queue.deinit();
        try queue.append(source);
        while (queue.items.len > 0) {
            const u = queue.removeLast();
            const ux = u % width;
            const uy = u / width;
            const dirs = [_]struct { dx: isize, dy: isize }{
                .{ .dx = 1, .dy = 0 },
                .{ .dx = -1, .dy = 0 },
                .{ .dx = 0, .dy = 1 },
                .{ .dx = 0, .dy = -1 },
            };
            for (dirs) |dir| {
                const nx = @intCast(isize, ux) + dir.dx;
                const ny = @intCast(isize, uy) + dir.dy;
                if (nx < 0 or ny < 0 or nx >= width or ny >= height) continue;
                const v = @intCast(usize, ny * width + nx);
                if (parent[v] == u) {
                    dist[v] = dist[u] + 1.0;
                    try queue.append(v);
                }
            }
        }

        for (dist) |d, idx| {
            const x = idx % width;
            const y = idx / width;
            const expected = @floatFromInt(@abs(@intCast(isize, x) - @intCast(isize, 2))) +
                             @floatFromInt(@abs(@intCast(isize, y) - @intCast(isize, 2)));
            std.debug.assert(approxEqual(d, expected, 1e-5));
        }
    }

    std.debug.print("All tests passed.\n", .{});
}
