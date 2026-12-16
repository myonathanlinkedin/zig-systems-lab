const std = @import("std");
const core = @import("core.zig");

pub fn main() !void {
    // Run all unit tests.
    try testEmptyParameterSpace();
    try testExhaustiveSearchOptimality();
    try testDeterministicPerformanceModel();
    std.debug.print("All tests passed.\n", .{});
}

// -----------------------------------------------------------------------------
// Unit Tests
// -----------------------------------------------------------------------------

fn testEmptyParameterSpace() !void {
    const tuner = core.Tuner{
        .configs = &[_]core.Config{},
        .perfFn = dummyPerf,
    };
    const result = tuner.tune();
    std.debug.assert(result catch |e| e == core.TunerError.EmptyParameterSpace);
}

fn testExhaustiveSearchOptimality() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer std.debug.assert(!gpa.deinit());

    const allocator = &gpa.allocator;

    const blockSizes = [_]u32{ 32, 64, 128 };
    const gridSizes = [_]u32{ 10, 20 };
    const sharedMems = [_]u32{ 0, 16, 32 };

    const configs = try core.generateConfigs(allocator, &blockSizes, &gridSizes, &sharedMems);
    defer allocator.free(configs);

    const tuner = core.Tuner{
        .configs = configs,
        .perfFn = simplePerf,
    };

    const best = try tuner.tune();

    // simplePerf = (1000 / blockSize) + (gridSize * 0.1) + (sharedMem * 0.001)
    // The minimal value occurs at max blockSize, min gridSize, min sharedMem.
    std.debug.assert(best.blockSize == 128);
    std.debug.assert(best.gridSize == 10);
    std.debug.assert(best.sharedMem == 0);
}

fn testDeterministicPerformanceModel() !void {
    // Verify that the performance function is deterministic and monotonic
    // with respect to blockSize (larger blockSize => lower runtime).
    const cfgSmall = core.Config{ .blockSize = 32, .gridSize = 15, .sharedMem = 8 };
    const cfgLarge = core.Config{ .blockSize = 128, .gridSize = 15, .sharedMem = 8 };

    const perfSmall = simplePerf(cfgSmall);
    const perfLarge = simplePerf(cfgLarge);

    std.debug.assert(perfLarge < perfSmall);
}

// -----------------------------------------------------------------------------
// Helper Performance Functions
// -----------------------------------------------------------------------------

fn dummyPerf(_: core.Config) f64 {
    // Constant performance; never used in real search.
    return 1.0;
}

/// Simple deterministic model used for testing.
/// Lower return value indicates better performance.
fn simplePerf(cfg: core.Config) f64 {
    // Avoid division by zero – blockSize is always > 0 in generated configs.
    const blockTerm = 1000.0 / @intToFloat(f64, cfg.blockSize);
    const gridTerm = @intToFloat(f64, cfg.gridSize) * 0.1;
    const sharedTerm = @intToFloat(f64, cfg.sharedMem) * 0.001;
    return blockTerm + gridTerm + sharedTerm;
}
