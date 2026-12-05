const std = @import("std");
const core = @import("core.zig");

pub fn main() !void {
    const allocator = std.heap.page_allocator;

    // Create two pages of 64 rows each, holding u64 values.
    const Page64 = core.Page(u64, 64);
    const Table = core.PageTable(u64, 64);

    var page1 = try Page64.init(allocator);
    defer page1.deinit(allocator);

    var page2 = try Page64.init(allocator);
    defer page2.deinit(allocator);

    // Initialise page2 with a distinct sentinel value (42) for later verification.
    var i: usize = 0;
    while (i < 64) : (i += 1) {
        page2.store(i, 42);
    }

    var table = Table.init(page1);

    // --------------------------------------------------------------------
    // Concurrent increment test
    // --------------------------------------------------------------------
    const NumThreads = 8;
    const IterationsPerThread = 1_000;

    const incFn = struct {
        fn inc(old: u64) u64 {
            return old + 1;
        }
    }.inc;

    fn worker(t: usize, tbl: *Table, iters: usize) void {
        _ = t; // unused thread identifier
        const pg = tbl.get();
        var row: usize = 0;
        while (row < pg.len()) : (row += 1) {
            var k: usize = 0;
            while (k < iters) : (k += 1) {
                pg.update(row, @TypeOf(incFn), incFn);
            }
        }
    }

    var threads: [NumThreads]std.Thread = undefined;
    var t: usize = 0;
    while (t < NumThreads) : (t += 1) {
        threads[t] = try std.Thread.spawn(.{}, worker, .{ t, &table, IterationsPerThread });
    }

    // Wait for all workers.
    t = 0;
    while (t < NumThreads) : (t += 1) {
        threads[t].join();
    }

    // Verify final values.
    const expected = @as(u64, NumThreads * IterationsPerThread);
    i = 0;
    while (i < 64) : (i += 1) {
        const val = page1.load(i);
        std.debug.assert(val == expected);
    }

    // --------------------------------------------------------------------
    // Page replacement test
    // --------------------------------------------------------------------
    // Replace the current page with page2 atomically.
    table.replace(page2);

    // After replacement, all reads must see the sentinel value 42.
    const current = table.get();
    i = 0;
    while (i < 64) : (i += 1) {
        const val = current.load(i);
        std.debug.assert(val == 42);
    }

    // Ensure that the old page (page1) still holds the incremented values.
    i = 0;
    while (i < 64) : (i += 1) {
        const val = page1.load(i);
        std.debug.assert(val == expected);
    }

    // All assertions passed.
    std.debug.print("All tests passed.\n", .{});
}
