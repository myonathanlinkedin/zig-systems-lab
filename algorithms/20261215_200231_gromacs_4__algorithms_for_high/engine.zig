const std = @import("std");
const types = @import("types.zig");
const Vec3 = types.Vec3;
const Particle = types.Particle;
const Cell = types.Cell;
const Grid = types.Grid;
const Domain = types.Domain;

pub fn buildGrid(
    allocator: *std.mem.Allocator,
    particles: []const Particle,
    cellSize: f64,
    boxSize: Vec3,
) !Grid {
    // Determine number of cells per dimension (ceil)
    const dimX = @intFromFloat(@ceil(boxSize.x / cellSize));
    const dimY = @intFromFloat(@ceil(boxSize.y / cellSize));
    const dimZ = @intFromFloat(@ceil(boxSize.z / cellSize));
    const cellCount = dimX * dimY * dimZ;

    // Allocate cells
    var cells = try allocator.alloc(Cell, cellCount);
    for (cells) |*c| {
        c.* = .{ .start = 0, .count = 0 };
    }

    // First pass: count particles per cell
    var cellParticleCounts = try allocator.alloc(usize, cellCount);
    defer allocator.free(cellParticleCounts);
    for (cellParticleCounts) |*c| *c = 0;

    const invCellSize = 1.0 / cellSize;
    for (particles) |p| {
        const ix = @intFromFloat(@floor(p.pos.x * invCellSize));
        const iy = @intFromFloat(@floor(p.pos.y * invCellSize));
        const iz = @intFromFloat(@floor(p.pos.z * invCellSize));
        const cx = @min(ix, dimX - 1);
        const cy = @min(iy, dimY - 1);
        const cz = @min(iz, dimZ - 1);
        const idx = cx + dimX * (cy + dimY * cz);
        cellParticleCounts[idx] += 1;
    }

    // Prefix sum to compute start offsets
    var offset: usize = 0;
    for (cellParticleCounts) |cnt, i| {
        cells[i].start = offset;
        cells[i].count = cnt;
        offset += cnt;
    }

    // Allocate flat particle index array
    var particleIndices = try allocator.alloc(usize, particles.len);
    // Temporary cursor per cell to fill indices
    var cursor = try allocator.alloc(usize, cellCount);
    defer allocator.free(cursor);
    for (cursor) |*c| *c = 0;

    // Second pass: fill particleIndices
    for (particles) |p| {
        const ix = @intFromFloat(@floor(p.pos.x * invCellSize));
        const iy = @intFromFloat(@floor(p.pos.y * invCellSize));
        const iz = @intFromFloat(@floor(p.pos.z * invCellSize));
        const cx = @min(ix, dimX - 1);
        const cy = @min(iy, dimY - 1);
        const cz = @min(iz, dimZ - 1);
        const idx = cx + dimX * (cy + dimY * cz);
        const posInCell = cells[idx].start + cursor[idx];
        particleIndices[posInCell] = p.id;
        cursor[idx] += 1;
    }

    // Clean up temporary count array
    allocator.free(cellParticleCounts);

    return Grid{
        .cells = cells,
        .particleIndices = particleIndices,
        .cellSize = cellSize,
        .dimX = dimX,
        .dimY = dimY,
        .dimZ = dimZ,
    };
}

pub fn neighborList(
    allocator: *std.mem.Allocator,
    grid: Grid,
    particles: []const Particle,
    cutoff: f64,
    targetId: usize,
) ![]usize {
    // Locate target particle
    var targetPos: ?Vec3 = null;
    for (particles) |p| {
        if (p.id == targetId) {
            targetPos = p.pos;
            break;
        }
    }
    const pos = targetPos orelse return error.TargetNotFound;

    const invCellSize = 1.0 / grid.cellSize;
    const cx = @intFromFloat(@floor(pos.x * invCellSize));
    const cy = @intFromFloat(@floor(pos.y * invCellSize));
    const cz = @intFromFloat(@floor(pos.z * invCellSize));

    const radiusCells = @intFromFloat(@ceil(cutoff / grid.cellSize));
    var neighbors = std.ArrayList(usize).init(allocator);
    defer neighbors.deinit();

    const dimX = grid.dimX;
    const dimY = grid.dimY;
    const dimZ = grid.dimZ;

    for (dz = -radiusCells; dz <= radiusCells; dz += 1) {
        const z = @intCast(isize, cz) + dz;
        if (z < 0 or z >= @intCast(isize, dimZ)) continue;
        for (dy = -radiusCells; dy <= radiusCells; dy += 1) {
            const y = @intCast(isize, cy) + dy;
            if (y < 0 or y >= @intCast(isize, dimY)) continue;
            for (dx = -radiusCells; dx <= radiusCells; dx += 1) {
                const x = @intCast(isize, cx) + dx;
                if (x < 0 or x >= @intCast(isize, dimX)) continue;
                const cellIdx = grid.index(@intCast(usize, x), @intCast(usize, y), @intCast(usize, z));
                const cell = grid.cells[cellIdx];
                const start = cell.start;
                const end = start + cell.count;
                for (grid.particleIndices[start..end]) |pid| {
                    if (pid == targetId) continue;
                    const other = particles[pid];
                    if (pos.distance(other.pos) <= cutoff) {
                        try neighbors.append(pid);
                    }
                }
            }
        }
    }

    return try neighbors.toOwnedSlice();
}

pub fn balanceDomains(
    allocator: *std.mem.Allocator,
    grid: Grid,
    particles: []const Particle,
    domainCount: usize,
) ![]Domain {
    const totalParticles = particles.len;
    const targetPerDomain = @divFloor(totalParticles, domainCount);
    var domains = try allocator.alloc(Domain, domainCount);
    var currentDomain = usize(0);
    var currentStart = usize(0);
    var accumulated = usize(0);
    var remainingCells = grid.cells.len;
    var remainingDomains = domainCount;

    for (cellIdx, cell) in grid.cells {
        accumulated += cell.count;
        remainingCells -= 1;
        // Decide whether to close current domain
        const cellsLeftForOthers = remainingCells;
        const domainsLeftForOthers = remainingDomains - 1;
        const minCellsNeeded = if (domainsLeftForOthers > 0) domainsLeftForOthers else 0;
        const canClose = (accumulated >= targetPerDomain) and (cellsLeftForOthers >= minCellsNeeded);
        if (canClose or (cellIdx == grid.cells.len - 1)) {
            domains[currentDomain] = Domain{
                .startCell = currentStart,
                .endCell = cellIdx + 1, // exclusive
                .particleCount = accumulated,
            };
            currentDomain += 1;
            if (currentDomain >= domainCount) break;
            currentStart = cellIdx + 1;
            accumulated = 0;
            remainingDomains -= 1;
        }
    }

    // If fewer domains were filled (possible when domainCount > cells), fill remaining with empty domains
    while (currentDomain < domainCount) : (currentDomain += 1) {
        domains[currentDomain] = Domain{
            .startCell = grid.cells.len,
            .endCell = grid.cells.len,
            .particleCount = 0,
        };
    }

    return domains;
}
