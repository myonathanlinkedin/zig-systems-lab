const std = @import("std");
const core = @import("core.zig");

pub fn main() !void {
    const allocator = std.heap.page_allocator;

    // Test 1: simple linear assembly
    {
        var g = core.Graph.init(&allocator, 3);
        defer g.deinit();

        try g.addRead("AAACCCGGGTTT");
        try g.addRead("CCCGGGTTTAAA");

        const contigs = try g.assemble(&allocator);
        defer {
            for (contigs.items) |c| allocator.free(c);
            contigs.deinit();
        }

        // Expect a single contig "AAACCCGGGTTTAAA"
        std.debug.assert(contigs.items.len == 1);
        const expected = "AAACCCGGGTTTAAA";
        std.debug.assert(std.mem.eql(u8, contigs.items[0], expected));
    }

    // Test 2: branching repeat
    {
        var g = core.Graph.init(&allocator, 4);
        defer g.deinit();

        // Reads covering a repeat "ATAT" with two different extensions
        try g.addRead("GGATATCC");
        try g.addRead("TTATATGG");

        const contigs = try g.assemble(&allocator);
        defer {
            for (contigs.items) |c| allocator.free(c);
            contigs.deinit();
        }

        // Should produce two contigs: "GGATATCC" and "TTATATGG"
        std.debug.assert(contigs.items.len == 2);
        var found1 = false;
        var found2 = false;
        for (contigs.items) |c| {
            if (std.mem.eql(u8, c, "GGATATCC")) found1 = true;
            if (std.mem.eql(u8, c, "TTATATGG")) found2 = true;
        }
        std.debug.assert(found1 and found2);
    }

    // Test 3: tip removal (node with indegree 0, outdegree 1)
    {
        var g = core.Graph.init(&allocator, 3);
        defer g.deinit();

        try g.addRead("AAA");
        try g.addRead("AAT");
        try g.addRead("ATG");

        const contigs = try g.assemble(&allocator);
        defer {
            for (contigs.items) |c| allocator.free(c);
            contigs.deinit();
        }

        // Expected contig "AAATG"
        std.debug.assert(contigs.items.len == 1);
        std.debug.assert(std.mem.eql(u8, contigs.items[0], "AAATG"));
    }

    // All tests passed
    std.debug.print("All tests passed.\n", .{});
}
