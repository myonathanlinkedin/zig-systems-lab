const std = @import("std");

pub const Vec2 = struct {
    x: f64,
    y: f64,

    pub fn distance(self: @This(), other: @This()) f64 {
        return std.math.hypot(self.x - other.x, self.y - other.y);
    }
};

pub const Node = struct {
    pos: Vec2,
    parent: ?usize, // index of parent node in Tree.nodes, null for root
    cost: f64,      // cost from root to this node
};

pub const Tree = struct {
    allocator: *std.mem.Allocator,
    nodes: std.ArrayList(Node),

    pub fn init(allocator: *std.mem.Allocator) Tree {
        return Tree{
            .allocator = allocator,
            .nodes = std.ArrayList(Node).init(allocator),
        };
    }

    pub fn deinit(self: *Tree) void {
        self.nodes.deinit();
    }

    pub fn addRoot(self: *Tree, pos: Vec2) !usize {
        const root = Node{
            .pos = pos,
            .parent = null,
            .cost = 0.0,
        };
        try self.nodes.append(root);
        return self.nodes.items.len - 1;
    }

    pub fn addNode(self: *Tree, pos: Vec2, parent: usize, cost: f64) !usize {
        const n = Node{
            .pos = pos,
            .parent = parent,
            .cost = cost,
        };
        try self.nodes.append(n);
        return self.nodes.items.len - 1;
    }

    // Linear nearest neighbor search
    pub fn nearest(self: *Tree, point: Vec2) usize {
        var best_idx: usize = 0;
        var best_dist = std.math.inf_f64;
        for (self.nodes.items) |node, idx| {
            const d = node.pos.distance(point);
            if (d < best_dist) {
                best_dist = d;
                best_idx = idx;
            }
        }
        return best_idx;
    }

    // Return indices of nodes within radius of point (excluding the point itself)
    pub fn near(self: *Tree, point: Vec2, radius: f64) []usize {
        var list = std.ArrayList(usize).init(self.allocator);
        defer list.deinit(); // caller must copy if needed
        for (self.nodes.items) |node, idx| {
            if (node.pos.distance(point) <= radius) {
                list.appendAssumeCapacity(idx);
            }
        }
        return list.toOwnedSlice();
    }

    // Retrieve path from node index back to root
    pub fn pathToRoot(self: *Tree, idx: usize) []Vec2 {
        var path = std.ArrayList(Vec2).init(self.allocator);
        var cur = idx;
        while (true) {
            const node = self.nodes.items[cur];
            path.appendAssumeCapacity(node.pos);
            if (node.parent) |p| {
                cur = p;
            } else break;
        }
        // reverse to get root->goal order
        std.mem.reverse(Vec2, path.items);
        return path.toOwnedSlice();
    }
};

pub const RRTStarConfig = struct {
    start: Vec2,
    goal: Vec2,
    x_min: f64,
    x_max: f64,
    y_min: f64,
    y_max: f64,
    max_iters: usize,
    step_size: f64,
    search_radius: f64,
};

pub fn rrtStar(allocator: *std.mem.Allocator, cfg: RRTStarConfig) !Tree {
    var tree = Tree.init(allocator);
    defer if (tree.nodes.items.len == 0) tree.deinit(); // keep alive on success

    const root_idx = try tree.addRoot(cfg.start);
    _ = root_idx; // silence unused warning

    var prng = std.rand.DefaultPrng.init(0);
    const rand = &prng.random();

    // Simple collision checker: always free (pure environment)
    const collisionFree = struct {
        pub fn check(_: Vec2, _: Vec2) bool { return true; }
    }.check;

    var goal_reached_idx: ?usize = null;

    var i: usize = 0;
    while (i < cfg.max_iters) : (i += 1) {
        // Sample random point
        const rand_x = cfg.x_min + rand.float(f64) * (cfg.x_max - cfg.x_min);
        const rand_y = cfg.y_min + rand.float(f64) * (cfg.y_max - cfg.y_min);
        const x_rand = Vec2{ .x = rand_x, .y = rand_y };

        // Find nearest node in the tree
        const x_nearest_idx = tree.nearest(x_rand);
        const x_nearest = tree.nodes.items[x_nearest_idx].pos;

        // Steer towards x_rand
        const dir = Vec2{
            .x = x_rand.x - x_nearest.x,
            .y = x_rand.y - x_nearest.y,
        };
        const dist = std.math.hypot(dir.x, dir.y);
        const step = if (dist > cfg.step_size) cfg.step_size else dist;
        const scale = step / dist;
        const x_new = Vec2{
            .x = x_nearest.x + dir.x * scale,
            .y = x_nearest.y + dir.y * scale,
        };

        // Collision check (always true here)
        if (!collisionFree(x_nearest, x_new)) continue;

        // Find near vertices
        const near_idxs = tree.near(x_new, cfg.search_radius);
        defer allocator.free(near_idxs);

        // Choose parent that gives minimum cost
        var min_cost = tree.nodes.items[x_nearest_idx].cost + x_nearest.distance(x_new);
        var min_parent = x_nearest_idx;

        for (near_idxs) |idx| {
            const node = tree.nodes.items[idx];
            if (!collisionFree(node.pos, x_new)) continue;
            const c = node.cost + node.pos.distance(x_new);
            if (c < min_cost) {
                min_cost = c;
                min_parent = idx;
            }
        }

        const new_idx = try tree.addNode(x_new, min_parent, min_cost);

        // Rewire nearby nodes if cheaper through x_new
        for (near_idxs) |idx| {
            const node = tree.nodes.items[idx];
            const potential_cost = tree.nodes.items[new_idx].cost + x_new.distance(node.pos);
            if (potential_cost < node.cost and collisionFree(x_new, node.pos)) {
                // Update parent and cost
                tree.nodes.items[idx].parent = new_idx;
                tree.nodes.items[idx].cost = potential_cost;
            }
        }

        // Check if goal is within step_size
        if (x_new.distance(cfg.goal) <= cfg.step_size) {
            // Connect to goal if collision free
            if (collisionFree(x_new, cfg.goal)) {
                const goal_cost = tree.nodes.items[new_idx].cost + x_new.distance(cfg.goal);
                const goal_idx = try tree.addNode(cfg.goal, new_idx, goal_cost);
                goal_reached_idx = goal_idx;
                break;
            }
        }
    }

    // If goal not reached, keep tree as is
    if (goal_reached_idx) |idx| {
        // Trim tree to keep only nodes that are ancestors of goal
        // (optional for this pure implementation)
        _ = idx;
    }

    // Return the constructed tree (ownership transferred to caller)
    return tree;
}
