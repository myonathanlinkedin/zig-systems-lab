const std = @import("std");
const engine_mod = @import("engine.zig");

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer std.debug.assert(!gpa.deinit());

    const allocator = &gpa.allocator;

    // Deterministic PRNG for reproducible tests
    var prng_state = std.rand.DefaultPrng.init(0xdeadbeef);
    const prng = &prng_state.random();

    var eng = try engine_mod.Engine.init(allocator, prng);
    defer eng.deinit();

    // Insert a set of typical user‑space utilities
    const utilities = [_][]const u8{ "ls", "cat", "grep", "awk", "sed", "tar", "ssh", "curl" };
    for (utilities) |u| {
        try eng.addUtility(u);
    }

    // Verify that duplicate insertion does not corrupt the trie
    try eng.addUtility("ls"); // duplicate

    // Generate 20 mutated inputs
    const mutations = try eng.fuzzInputs(20);
    defer {
        // Free each mutated string
        for (mutations) |m| {
            allocator.free(m);
        }
        allocator.free(mutations);
    }

    // Basic sanity checks
    std.debug.assert(mutations.len == 20);
    for (mutations) |m| {
        // Mutated strings must be non‑empty
        std.debug.assert(m.len > 0);
        // They must differ from any original utility name
        var same_as_original = false;
        for (utilities) |orig| {
            if (std.mem.eql(u8, m, orig)) {
                same_as_original = true;
                break;
            }
        }
        std.debug.assert(!same_as_original);
    }

    // Edge‑case: ensure that the engine can handle an empty utility set
    var emptyEng = try engine_mod.Engine.init(allocator, prng);
    defer emptyEng.deinit();
    // No utilities added; fuzzInputs should return an empty slice without error
    const emptyMut = try emptyEng.fuzzInputs(5);
    std.debug.assert(emptyMut.len == 0);
    allocator.free(emptyMut);
}
