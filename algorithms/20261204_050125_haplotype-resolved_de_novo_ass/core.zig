const std = @import("std");

pub const Graph = struct {
    allocator: *std.mem.Allocator,
    nodes: std.AutoHashMap(usize, []u8),
    adjacency: std.AutoHashMap(usize, std.ArrayList(Edge)),
    next_id: usize,

    const Edge = struct {
        to: usize,
        orientation: bool,
        haplotype: ?u8,
    };

    const Error = error{
        NodeNotFound,
        EdgeNotFound,
    };

    pub fn init(allocator: *std.mem.Allocator) !Graph {
        return Graph{
            .allocator = allocator,
            .nodes = std.AutoHashMap(usize, []u8).init(allocator),
            .adjacency = std.AutoHashMap(usize, std.ArrayList(Edge)).init(allocator),
            .next_id = 0,
        };
    }

    pub fn deinit(self: *Graph) void {
        var node_it = self.nodes.iterator();
        while (node_it.next()) |kv| {
            self.allocator.free(kv.value);
        }
        var adj_it = self.adjacency.iterator();
        while (adj_it.next()) |kv| {
            kv.value.deinit();
        }
        self.nodes.deinit();
        self.adjacency.deinit();
    }

    pub fn addNode(self: *Graph, seq: []const u8) !usize {
        const id = self.next_id;
        self.next_id += 1;
        const copy = try self.allocator.alloc(u8, seq.len);
        std.mem.copy(u8, copy, seq);
        try self.nodes.put(id, copy);
        try self.adjacency.put(id, std.ArrayList(Edge).init(self.allocator));
        return id;
    }

    pub fn addEdge(self: *Graph, from: usize, to: usize, orientation: bool) !void {
        _ = orientation; // orientation not used in this simplified model
        if (!self.nodes.contains(from) or !self.nodes.contains(to)) {
            return Error.NodeNotFound;
        }
        const list = try self.adjacency.getPtr(from) orelse return Error.NodeNotFound;
        try list.append(Edge{ .to = to, .orientation = orientation, .haplotype = null });
    }

    pub fn assignHaplotype(self: *Graph, from: usize, to: usize, hap: u8) !void {
        const list = try self.adjacency.getPtr(from) orelse return Error.NodeNotFound;
        var found = false;
        for (list.items) |*e| {
            if (e.to == to) {
                e.haplotype = hap;
                found = true;
                break;
            }
        }
        if (!found) return Error.EdgeNotFound;
    }

    pub fn getHaplotypePath(self: *Graph, start: usize, hap: u8, allocator: *std.mem.Allocator) ![]usize {
        var visited = std.AutoHashMap(usize, void).init(allocator);
        defer visited.deinit();
        var queue = std.ArrayList(usize).init(allocator);
        defer queue.deinit();
        var result = std.ArrayList(usize).init(allocator);
        defer result.deinit();

        try visited.put(start, {});
        try queue.append(start);

        var idx: usize = 0;
        while (idx < queue.items.len) : (idx += 1) {
            const v = queue.items[idx];
            try result.append(v);
            const list = self.adjacency.get(v) orelse continue;
            for (list.items) |e| {
                if (e.haplotype) |h| {
                    if (h == hap) {
                        if (!visited.contains(e.to)) {
                            try visited.put(e.to, {});
                            try queue.append(e.to);
                        }
                    }
                }
            }
        }
        return try result.toOwnedSlice();
    }
};
