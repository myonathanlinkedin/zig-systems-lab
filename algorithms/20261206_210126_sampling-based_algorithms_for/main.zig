const std = @import("std");
const core = @import("core.zig");

pub fn main() !void {
    try testRRTStarBasic();
    std.debug.print("All tests passed.\n", .{});
}

// Helper to compute total length of a path
fn pathLength(path: []core.Vec2) f64 {
    var sum: f64 = 0.0;
    var i: usize = 1;
    while (i < path.len) : (i += 1) {
        sum += path[i - 1].distance(path[i]);
    }
    return sum;
}

// Unit test for RRT* in an empty 2D square
fn testRRTStarBasic() !void {
    const allocator = std.heap.page_allocator;

    const cfg = core.RRTStarConfig{
        .start = core.Vec2{ .x = 0.0, .y = 0.0 },
        .goal = core.Vec2{ .x = 10.0, .y = 10.0 },
        .x_min = 0.0,
        .x_max = 10.0,
        .y_min = 0.0,
        .y_max = 10.0,
        .max_iters = 2000,
        .step_size = 1.0,
        .search_radius = 2.5,
    };

    var tree = try core.rrtStar(allocator, cfg);
    defer tree.deinit();

    // Find the goal node index (the last node should be the goal if reached)
    var goal_idx: ?usize = null;
    for (tree.nodes.items) |node, idx| {
        if (node.pos.x == cfg.goal.x and node.pos.y == cfg.goal.y) {
            goal_idx = idx;
            break;
        }
    }

    std.debug.assert(goal_idx != null);

    const path = tree.pathToRoot(goal_idx.?);
    defer allocator.free(path);

    // Path must start at start and end at goal
    std.debug.assert(path[0].x == cfg.start.x and path[0].y == cfg.start.y);
    std.debug.assert(path[path.len - 1].x == cfg.goal.x and path[path.len - 1].y == cfg.goal.y);

    // Path length should be within 1.5× Euclidean distance (optimality bound for this simple case)
    const euclid = cfg.start.distance(cfg.goal);
    const length = pathLength(path);
    std.debug.assert(length <= euclid * 1.5);

    // Additional sanity: cost stored in goal node equals path length (within epsilon)
    const goal_node = tree.nodes.items[goal_idx.?];
    const epsilon = 1e-6;
    std.debug.assert(@abs(goal_node.cost - length) < epsilon);
}

// Benchmarks (optional, kept lightweight)
test "benchmark rrtstar 1000 iters" {
    const allocator = std.heap.page_allocator;
    const cfg = core.RRTStarConfig{
        .start = core.Vec2{ .x = 0.0, .y = 0.0 },
        .goal = core.Vec2{ .x = 10.0, .y = 10.0 },
        .x_min = 0.0,
        .x_max = 10.0,
        .y_min = 0.0,
        .y_max = 10.0,
        .max_iters = 1000,
        .step_size = 1.0,
        .search_radius = 2.5,
    };
    const start = std.time.milliTimestamp();
    var tree = try core.rrtStar(allocator, cfg);
    defer tree.deinit();
    const elapsed = std.time.milliTimestamp() - start;
    std.debug.print("RRT* 1000 iters elapsed: {} ms\n", .{elapsed});
}
