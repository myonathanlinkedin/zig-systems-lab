const std = @import("std");
const core = @import("core.zig");

pub fn main() !void {
    const allocator = std.heap.page_allocator;

    // Test 1: isolated vertex removal
    var g1 = try core.Graph.init(&allocator, 5);
    defer g1.deinit();
    try g1.addEdge(0, 1);
    var k1: usize = 2;
    try core.kernelize(&g1, &k1);
    const active1 = try g1.activeVertices();
    defer allocator.free(active1);
    std.debug.assert(active1.len == 2); // only vertices 0 and 1 remain

    // Test 2: twin merging
    var g2 = try core.Graph.init(&allocator, 4);
    defer g2.deinit();
    try g2.addEdge(0, 2);
    try g2.addEdge(1, 2);
    try g2.addEdge(2, 3);
    var k2: usize = 1;
    try core.kernelize(&g2, &k2);
    const active2 = try g2.activeVertices();
    defer allocator.free(active2);
    std.debug.assert(active2.len == 3); // one twin removed

    // Test 3: unsolvable degree bound
    var g3 = try core.Graph.init(&allocator, 3);
    defer g3.deinit();
    try g3.addEdge(0, 1);
    try g3.addEdge(0, 2);
    try g3.addEdge(1, 2);
    var k3: usize = 0;
    const res3 = core.kernelize(&g3, &k3);
    std.debug.assert(res3 == core.error.NoSolution);

    // Test 4: degree bound reduction
    var g4 = try core.Graph.init(&allocator, 4);
    defer g4.deinit();
    try g4.addEdge(0, 1);
    try g4.addEdge(0, 2);
    try g4.addEdge(0, 3);
    var k4: usize = 1;
    try core.kernelize(&g4, &k4);
    std.debug.assert(k4 == 0); // one edge edited
    const deg0 = g4.degree(0);
    std.debug.assert(deg0 == 0); // degree reduced to ≤ 2*k (now 0)
}
