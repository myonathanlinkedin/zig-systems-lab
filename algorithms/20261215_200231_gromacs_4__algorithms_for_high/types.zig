const std = @import("std");

pub const Vec3 = struct {
    x: f64,
    y: f64,
    z: f64,

    pub fn distance(self: @This(), other: @This()) f64 {
        const dx = self.x - other.x;
        const dy = self.y - other.y;
        const dz = self.z - other.z;
        return @sqrt(dx * dx + dy * dy + dz * dz);
    }
};

pub const Particle = struct {
    id: usize,
    pos: Vec3,
};

pub const Cell = struct {
    start: usize, // start index in particleIndices array
    count: usize, // number of particles in this cell
};

pub const Grid = struct {
    cells: []Cell,               // length = dimX * dimY * dimZ
    particleIndices: []usize,    // flat list of particle ids ordered by cell
    cellSize: f64,
    dimX: usize,
    dimY: usize,
    dimZ: usize,

    pub fn index(self: @This(), x: usize, y: usize, z: usize) usize {
        return x + self.dimX * (y + self.dimY * z);
    }

    pub fn cellCoordinates(self: @This(), cellIdx: usize) struct { x: usize, y: usize, z: usize } {
        const z = cellIdx / (self.dimX * self.dimY);
        const rem = cellIdx % (self.dimX * self.dimY);
        const y = rem / self.dimX;
        const x = rem % self.dimX;
        return .{ .x = x, .y = y, .z = z };
    }
};

pub const Domain = struct {
    startCell: usize, // inclusive
    endCell: usize,   // exclusive
    particleCount: usize,
};
