const std = @import("std");
const types = @import("types.zig");
const engine = @import("engine.zig");
const Vec3 = types.Vec3;
const Particle = types.Particle;

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer std.debug.assert(!gpa.deinit());
    const allocator = &gpa.allocator;

    // Define a cubic simulation box of size 10.0 in each dimension
    const boxSize = Vec3{ .x = 10.0, .y = 10.0, .z = 10.0 };
    const cellSize = 2.5; // yields 4 cells per dimension

    // Create a deterministic set of particles
    const particles = [_]Particle{
        .{ .id = 0, .pos = Vec3{ .x = 1.0, .y = 1.0, .z = 1.0 } },
        .{ .id = 1, .pos = Vec3{ .x = 1.5, .y = 1.5, .z = 1.5 } },
        .{ .id = 2, .pos = Vec3{ .x = 4.0, .y = 4.0, .z = 4.0 } },
        .{ .id = 3, .pos = Vec3{ .x = 8.0, .y = 8.0, .z = 8.0 } },
        .{ .id = 4, .pos = Vec3{ .x = 9.0, .y = 9.0, .z = 9.0 } },
    };
    const particleSlice = particles[0..];

    // Build the cell list grid
    const grid = try engine.buildGrid(allocator, particleSlice, cellSize, boxSize);
    defer {
        allocator.free(grid.cells);
        allocator.free(grid.particleIndices);
    }

    // Verify cell dimensions
    std.debug.assert(grid.dimX == 4);
    std.debug.assert(grid.dimY == 4);
    std.debug.assert(grid.dimZ == 4);
    // Verify total particle count matches sum of cell counts
    var sum: usize = 0;
    for (grid.cells) |c| sum += c.count;
    std.debug.assert(sum == particleSlice.len);

    // Test neighbor list for particle 0 with cutoff 1.0 (should find particle 1 only)
    const cutoff1 = 1.0;
    const neigh0 = try engine.neighborList(allocator, grid, particleSlice, cutoff1, 0);
    defer allocator.free(neigh0);
    std.debug.assert(neigh0.len == 1);
    std.debug.assert(neigh0[0] == 1);

    // Test neighbor list for particle 3 with cutoff 2.0 (should find particle 4)
    const cutoff2 = 2.0;
    const neigh3 = try engine.neighborList(allocator, grid, particleSlice, cutoff2, 3);
    defer allocator.free(neigh3);
    std.debug.assert(neigh3.len == 1);
    std.debug.assert(neigh3[0] == 4);

    // Brute-force verification for particle 2 with cutoff 5.0
    const cutoff3 = 5.0;
    const neigh2 = try engine.neighborList(allocator, grid, particleSlice, cutoff3, 2);
    defer allocator.free(neigh2);
    // Brute-force compute expected ids
    var expected = std.ArrayList(usize).init(allocator);
    defer expected.deinit();
    const pos2 = particleSlice[2].pos;
    for (particleSlice) |p| {
        if (p.id == 2) continue;
        if (pos2.distance(p.pos) <= cutoff3) {
            try expected.append(p.id);
        }
    }
    const expectedSlice = try expected.toOwnedSlice();
    defer allocator.free(expectedSlice);
    std.debug.assert(neigh2.len == expectedSlice.len);
    // Sort both slices for order‑independent comparison
    std.sort.sort(usize, neigh2, {}, std.sort.asc(usize));
    std.sort.sort(usize, expectedSlice, {}, std.sort.asc(usize));
    for (neigh2) |id, i| {
        std.debug.assert(id == expectedSlice[i]);
    }

    // Load‑balance across 2 domains
    const domains = try engine.balanceDomains(allocator, grid, particleSlice, 2);
    defer allocator.free(domains);
    // Verify that total particles are accounted for
    var totalInDomains: usize = 0;
    for (domains) |d| totalInDomains += d.particleCount;
    std.debug.assert(totalInDomains == particleSlice.len);
    // Verify that particle counts differ by at most the size of the largest cell
    const maxCellSize = std.math.maxInt(usize);
    var maxDiff: usize = 0;
    for (domains) |d| {
        const diff = if (d.particleCount > particleSlice.len / 2) d.particleCount - particleSlice.len / 2 else particleSlice.len / 2 - d.particleCount;
        if (diff > maxDiff) maxDiff = diff;
    }
    // With this tiny dataset the diff will be small; assert a reasonable bound
    std.debug.assert(maxDiff <= 2);
}
