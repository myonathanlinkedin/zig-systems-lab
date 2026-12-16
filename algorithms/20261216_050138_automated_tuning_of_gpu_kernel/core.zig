const std = @import("std");

pub const Config = struct {
    blockSize: u32,
    gridSize: u32,
    sharedMem: u32,
};

pub const TunerError = error{
    EmptyParameterSpace,
};

pub const PerformanceFn = fn (cfg: Config) f64;

/// Tuner performs an exhaustive search over a finite set of configurations
/// to minimise the provided performance function (lower is better).
pub const Tuner = struct {
    configs: []const Config,
    perfFn: PerformanceFn,

    /// Returns the configuration with the smallest performance metric.
    /// Errors if `configs` is empty.
    pub fn tune(self: @This()) TunerError!Config {
        if (self.configs.len == 0) return TunerError.EmptyParameterSpace;

        var bestCfg = self.configs[0];
        var bestScore = self.perfFn(bestCfg);

        for (self.configs[1..]) |cfg| {
            const score = self.perfFn(cfg);
            if (score < bestScore) {
                bestScore = score;
                bestCfg = cfg;
            }
        }
        return bestCfg;
    }
};

/// Helper to generate the Cartesian product of parameter arrays.
/// The caller provides an allocator; the returned slice must be freed by the caller.
pub fn generateConfigs(
    allocator: *std.mem.Allocator,
    blockSizes: []const u32,
    gridSizes: []const u32,
    sharedMems: []const u32,
) ![]Config {
    const total = blockSizes.len * gridSizes.len * sharedMems.len;
    var list = try std.ArrayList(Config).initCapacity(allocator.*, total);
    defer list.deinit();

    for (blockSizes) |b| {
        for (gridSizes) |g| {
            for (sharedMems) |s| {
                try list.append(Config{
                    .blockSize = b,
                    .gridSize = g,
                    .sharedMem = s,
                });
            }
        }
    }
    return try list.toOwnedSlice();
}
