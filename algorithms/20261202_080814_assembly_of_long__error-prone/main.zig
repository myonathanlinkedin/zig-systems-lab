const std = @import("std");
const core = @import("core.zig");

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = &gpa.allocator;

    const k: usize = 3;
    var graph = try core.Graph.init(allocator, k);
    defer graph.deinit();

    // Example reads that should assemble into "ATGCGTA"
    const reads = [_][]const u8{
        "ATGCG",
        "TGCGT",
        "GCGTA",
    };
    for (reads) |r| {
        try graph.addRead(r);
    }

    const contigs = try graph.assemble(allocator);
    defer {
        for (contigs) |c| allocator.free(c);
        allocator.free(contigs);
    }

    // Expect exactly one contig "ATGCGTA"
    std.debug.assert(contigs.len == 1);
    const expected = "ATGCGTA";
    std.debug.assert(std.mem.eql(u8, contigs[0], expected));

    // Additional sanity checks
    // Ensure each contig length >= k
    for (contigs) |c| {
        std.debug.assert(c.len >= k);
    }

    // Print result (optional, not required for verification)
    // std.debug.print("Assembled contig: {s}\n", .{contigs[0]});
}

// Unit tests using Zig's test blocks (they also run under `zig test`)
test "graph assembly simple case" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = &gpa.allocator;

    const k: usize = 3;
    var graph = try core.Graph.init(allocator, k);
    defer graph.deinit();

    const reads = [_][]const u8{
        "ATGCG",
        "TGCGT",
        "GCGTA",
    };
    for (reads) |r| {
        try graph.addRead(r);
    }

    const contigs = try graph.assemble(allocator);
    defer {
        for (contigs) |c| allocator.free(c);
        allocator.free(contigs);
    }

    try std.testing.expect(contigs.len == 1);
    try std.testing.expect(std.mem.eql(u8, contigs[0], "ATGCGTA"));
}

// Test handling of reads shorter than k (should be ignored)
test "ignore short reads" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = &gpa.allocator;

    const k: usize = 5;
    var graph = try core.Graph.init(allocator, k);
    defer graph.deinit();

    const reads = [_][]const u8{
        "ACG", // too short
        "ACGTG", // exactly k
        "CGTGA",
    };
    for (reads) |r| {
        try graph.addRead(r);
    }

    const contigs = try graph.assemble(allocator);
    defer {
        for (contigs) |c| allocator.free(c);
        allocator.free(contigs);
    }

    // Expected contig: "ACGTGA"
    try std.testing.expect(contigs.len == 1);
    try std.testing.expect(std.mem.eql(u8, contigs[0], "ACGTGA"));
}

// Test branching structure
test "branching graph" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = &gpa.allocator;

    const k: usize = 3;
    var graph = try core.Graph.init(allocator, k);
    defer graph.deinit();

    // Reads forming a fork: ATG -> TGA and ATG -> TGC
    const reads = [_][]const u8{
        "ATGAA",
        "ATGCA",
    };
    for (reads) |r| {
        try graph.addRead(r);
    }

    const contigs = try graph.assemble(allocator);
    defer {
        for (contigs) |c| allocator.free(c);
        allocator.free(contigs);
    }

    // Should produce two contigs: "ATGAA" and "ATGCA"
    try std.testing.expect(contigs.len == 2);
    var found_a = false;
    var found_c = false;
    for (contigs) |c| {
        if (std.mem.eql(u8, c, "ATGAA")) found_a = true;
        if (std.mem.eql(u8, c, "ATGCA")) found_c = true;
    }
    try std.testing.expect(found_a);
    try std.testing.expect(found_c);
}
