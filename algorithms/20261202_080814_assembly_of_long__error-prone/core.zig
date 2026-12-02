const std = @import("std");

pub const Graph = struct {
    const Self = @This();

    allocator: *std.mem.Allocator,
    k: usize,
    nodes: std.ArrayList(Node),
    kmer_map: std.StringHashMap(usize),

    pub const Node = struct {
        kmer: []const u8,
        out: std.ArrayList(usize),
        indegree: usize,
    };

    pub fn init(allocator: *std.mem.Allocator, k: usize) !Self {
        var nodes = try std.ArrayList(Node).init(allocator);
        var kmer_map = try std.StringHashMap(usize).init(allocator);
        return Self{
            .allocator = allocator,
            .k = k,
            .nodes = nodes,
            .kmer_map = kmer_map,
        };
    }

    pub fn deinit(self: *Self) void {
        // Deallocate each node's adjacency list
        for (self.nodes.items) |*node| {
            node.out.deinit();
        }
        self.nodes.deinit();
        self.kmer_map.deinit();
    }

    fn getOrCreateNode(self: *Self, kmer: []const u8) !usize {
        const key = try std.mem.dupe(self.allocator, u8, kmer);
        defer self.allocator.free(key);
        const existing = self.kmer_map.get(key);
        if (existing) |idx| return idx;

        var out = try std.ArrayList(usize).init(self.allocator);
        const node = Node{
            .kmer = key,
            .out = out,
            .indegree = 0,
        };
        const idx = self.nodes.items.len;
        try self.nodes.append(node);
        try self.kmer_map.put(key, idx);
        return idx;
    }

    pub fn addRead(self: *Self, read: []const u8) !void {
        if (read.len < self.k) return; // too short, ignore
        var prev_idx_opt: ?usize = null;
        var i: usize = 0;
        while (i + self.k <= read.len) : (i += 1) {
            const kmer = read[i .. i + self.k];
            const cur_idx = try self.getOrCreateNode(kmer);
            if (prev_idx_opt) |prev_idx| {
                // add directed edge prev -> cur
                var prev_node = &self.nodes.items[prev_idx];
                // avoid duplicate edges (optional)
                try prev_node.out.append(cur_idx);
                self.nodes.items[cur_idx].indegree += 1;
            }
            prev_idx_opt = cur_idx;
        }
    }

    // Assemble contigs by traversing non-branching paths.
    pub fn assemble(self: *Self, allocator: *std.mem.Allocator) ![][]const u8 {
        var contigs = try std.ArrayList([]const u8).init(allocator);
        const n = self.nodes.items.len;
        var visited = try allocator.alloc(bool, n);
        defer allocator.free(visited);
        for (visited) |*v| v.* = false;

        // Helper to extend a path starting from (src, next)
        const extend = struct {
            fn run(self: *Self, src_idx: usize, next_idx: usize, visited: []bool, allocator: *std.mem.Allocator) ![]const u8 {
                var seq = try std.ArrayList(u8).init(allocator);
                defer seq.deinit();

                // start with src kmer
                try seq.appendSlice(self.nodes.items[src_idx].kmer);
                var cur_idx = next_idx;
                visited[src_idx] = true;
                visited[cur_idx] = true;

                // Append only the last base of each subsequent kmer
                while (true) {
                    const cur_node = &self.nodes.items[cur_idx];
                    // Append last character of cur_node.kmer
                    try seq.append(cur_node.kmer[self.k - 1]);

                    // Determine if we can continue linearly
                    if (cur_node.indegree != 1 or cur_node.out.items.len != 1) break;
                    const nxt = cur_node.out.items[0];
                    if (visited[nxt]) break; // avoid cycles
                    visited[nxt] = true;
                    cur_idx = nxt;
                }

                const result = try allocator.dupe(u8, seq.items);
                return result;
            }
        }.run;

        // Traverse from branching nodes (including tips)
        for (self.nodes.items) |node, idx| {
            const is_branch = node.indegree != 1 or node.out.items.len != 1;
            if (!is_branch) continue;
            for (node.out.items) |next_idx| {
                if (visited[idx] and visited[next_idx]) continue;
                const contig = try extend(self, idx, next_idx, visited, allocator);
                try contigs.append(contig);
            }
        }

        // Handle isolated cycles (all nodes degree 1)
        for (self.nodes.items) |node, idx| {
            if (visited[idx]) continue;
            // start a cycle
            var seq = try std.ArrayList(u8).init(allocator);
            defer seq.deinit();

            var cur_idx = idx;
            var first = true;
            while (true) {
                const cur_node = &self.nodes.items[cur_idx];
                if (first) {
                    try seq.appendSlice(cur_node.kmer);
                    first = false;
                } else {
                    try seq.append(cur_node.kmer[self.k - 1]);
                }
                visited[cur_idx] = true;
                if (cur_node.out.items.len != 1) break;
                const nxt = cur_node.out.items[0];
                if (visited[nxt]) break;
                cur_idx = nxt;
            }
            const result = try allocator.dupe(u8, seq.items);
            try contigs.append(result);
        }

        return contigs.toOwnedSlice();
    }
};
