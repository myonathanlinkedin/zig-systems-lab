const std = @import("std");

pub const Gradient = struct {
    x: f32,
    y: f32,
};

pub const Grid = struct {
    width: usize,
    height: usize,
    data: []Gradient,

    pub fn get(self: *const Grid, x: usize, y: usize) Gradient {
        return self.data[y * self.width + x];
    }

    pub fn set(self: *Grid, x: usize, y: usize, g: Gradient) void {
        self.data[y * self.width + x] = g;
    }
};

pub const NodeDist = struct {
    idx: usize,
    dist: f32,
};

pub const NodeDistComparator = struct {
    pub fn lessThan(a: NodeDist, b: NodeDist) bool {
        return a.dist < b.dist;
    }
};
