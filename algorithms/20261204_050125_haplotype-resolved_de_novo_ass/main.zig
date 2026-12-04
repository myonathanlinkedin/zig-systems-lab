const std = @import("std");
const core = @import("core.zig");

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer std.debug.assert(!gpa.deinit());
    const allocator = &gpa.allocator;

    var graph = try core.Graph.init(allocator);
    defer graph.deinit();

    const a = try graph.addNode("AT");
    const b = try graph.addNode("TC");
    const c = try graph.addNode("CG");
    const d = try graph.addNode("GA");

    try graph.addEdge(a, b, true);
    try graph.addEdge(b, c, true);
    try graph.addEdge(c, d, true);
    try graph.addEdge(a, c, true);

    try graph.assignHaplotype(a, b, 0);
    try graph.assignHaplotype(b, c, 0);
    try graph.assignHaplotype(c, d, 0);
    try graph.assignHaplotype(a, c, 1);

    const path0 = try graph.getHaplotypePath(a, 0, allocator);
    defer allocator.free(path0);
    std.debug.assert(path0.len == 4);
    std.debug.assert(path0[0] == a);
    std.debug.assert(path0[1] == b);
    std.debug.assert(path0[2] == c);
    std.debug.assert(path0[3] == d);

    const path1 = try graph.getHaplotypePath(a, 1, allocator);
    defer allocator.free(path1);
    std.debug.assert(path1.len == 2);
    std.debug.assert(path1[0] == a);
    std.debug.assert(path1[1] == c);
}
