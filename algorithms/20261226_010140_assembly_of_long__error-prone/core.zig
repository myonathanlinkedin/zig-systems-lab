const std = @import("std");

pub const Graph = struct {
    k: usize,
    // adjacency list: from kmer -> list of successor kmers
    nodes: std.AutoHashMap(u64, std.ArrayList(u64)),

    pub fn init(allocator: *std.mem.Allocator, k: usize) Graph {
        std.debug.assert(k > 0 and k <= 32); // 2 bits per base fits in u64
        return Graph{
            .k = k,
            .nodes = std.AutoHashMap(u64, std.ArrayList(u64)).init(allocator),
        };
    }

    pub fn deinit(self: *Graph) void {
        var it = self.nodes.iterator();
        while (it.next()) |entry| {
            entry.value_ptr.deinit();
        }
        self.nodes.deinit();
    }

    // Encode a k‑mer starting at `start` in `seq` into a u64.
    fn encodeKmer(seq: []const u8, start: usize, k: usize) !u64 {
        var val: u64 = 0;
        for (0..k) |i| {
            const base = seq[start + i];
            const bits = switch (base) {
                'A', 'a' => @as(u64, 0),
                'C', 'c' => @as(u64, 1),
                'G', 'g' => @as(u64, 2),
                'T', 't' => @as(u64, 3),
                else => return error.InvalidBase,
            };
            val = (val << 2) | bits;
        }
        return val;
    }

    // Decode a k‑mer value into a buffer of length k.
    fn decodeKmer(kmer: u64, k: usize, out: []u8) void {
        var v = kmer;
        for (0..k) |i| {
            const bits = @intCast(u8, v & 0b11);
            out[k - i - 1] = switch (bits) {
                0 => 'A',
                1 => 'C',
                2 => 'G',
                3 => 'T',
                else => 'N',
            };
            v >>= 2;
        }
    }

    fn addEdge(self: *Graph, from: u64, to: u64) !void {
        const maybe = try self.nodes.getOrPut(from);
        if (!maybe.found_existing) {
            maybe.value_ptr.* = std.ArrayList(u64).init(self.nodes.allocator);
        }
        try maybe.value_ptr.append(to);
    }

    pub fn addRead(self: *Graph, read: []const u8) !void {
        const n = read.len;
        if (n < self.k) return; // too short, ignore
        var prev = try encodeKmer(read, 0, self.k);
        // ensure first node exists
        _ = try self.nodes.getOrPut(prev);
        for (self.k..n) |i| {
            const cur = try encodeKmer(read, i - self.k + 1, self.k);
            // ensure node exists
            _ = try self.nodes.getOrPut(cur);
            try self.addEdge(prev, cur);
            prev = cur;
        }
    }

    // Assemble contigs by compressing linear chains.
    pub fn assemble(self: *Graph, allocator: *std.mem.Allocator) !std.ArrayList([]const u8) {
        // compute indegree for each node
        var indegree = std.AutoHashMap(u64, usize).init(allocator);
        defer indegree.deinit();

        var node_it = self.nodes.iterator();
        while (node_it.next()) |entry| {
            const from = entry.key_ptr.*;
            // ensure entry in indegree map
            if (!indegree.contains(from)) {
                try indegree.put(from, 0);
            }
            for (entry.value_ptr.items) |to| {
                const cur = indegree.get(to) orelse 0;
                try indegree.put(to, cur + 1);
                // also ensure 'to' exists in indegree map (for isolated nodes)
                if (!indegree.contains(to)) {
                    try indegree.put(to, 0);
                }
            }
        }

        var contigs = std.ArrayList([]const u8).init(allocator);
        defer contigs.deinit();

        var visited = std.AutoHashMap(u64, void).init(allocator);
        defer visited.deinit();

        var start_it = self.nodes.iterator();
        while (start_it.next()) |entry| {
            const node = entry.key_ptr.*;
            if (visited.contains(node)) continue;

            const indeg = indegree.get(node) orelse 0;
            const outdeg = entry.value_ptr.items.len;

            // start a contig if node is a branch point or tip
            if (indeg != 1 or outdeg != 1) {
                var cur = node;
                var seq_buf = std.ArrayList(u8).init(allocator);
                defer seq_buf.deinit();

                // write first k‑mer
                var tmp = try allocator.alloc(u8, self.k);
                defer allocator.free(tmp);
                decodeKmer(cur, self.k, tmp);
                try seq_buf.appendSlice(tmp);

                // walk forward
                while (true) {
                    visited.put(cur, {}) catch {};
                    const succs = self.nodes.get(cur) orelse break;
                    if (succs.items.len != 1) break;
                    const next = succs.items[0];
                    const indeg_next = indegree.get(next) orelse 0;
                    const outdeg_next = (self.nodes.get(next) orelse &std.ArrayList(u64){ .items = &[_]u64{} }).items.len;
                    if (indeg_next != 1 or outdeg_next != 1) {
                        // last node of linear chain
                        // append last base of next k‑mer
                        var last_base_buf = try allocator.alloc(u8, 1);
                        defer allocator.free(last_base_buf);
                        decodeKmer(next, self.k, last_base_buf);
                        try seq_buf.append(last_base_buf[self.k - 1]);
                        visited.put(next, {}) catch {};
                        break;
                    } else {
                        // internal linear node: append only last base
                        var tmp2 = try allocator.alloc(u8, self.k);
                        defer allocator.free(tmp2);
                        decodeKmer(next, self.k, tmp2);
                        try seq_buf.append(tmp2[self.k - 1]);
                        cur = next;
                    }
                }

                // store contig as a slice owned by allocator
                const contig = try allocator.dupe(u8, seq_buf.items);
                try contigs.append(contig);
            }
        }

        return contigs;
    }
};
