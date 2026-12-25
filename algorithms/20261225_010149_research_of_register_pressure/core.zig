const std = @import("std");

pub const UnrollPlanner = struct {
    /// Maximum number of registers the target architecture provides.
    max_regs: usize,
    /// Number of registers required by a single iteration of the loop body.
    per_iter_regs: usize,
    /// Additional registers needed for unrolled loop bookkeeping (e.g., induction variables).
    overhead_regs: usize,
    /// Upper bound on the unroll factor we are willing to consider.
    max_factor: usize,

    /// Compute the optimal unroll factor under the register pressure constraint.
    /// The heuristic maximises the factor while keeping total register usage ≤ max_regs.
    /// If multiple factors satisfy the constraint, the largest one is chosen.
    pub fn plan(self: UnrollPlanner) usize {
        var best_factor: usize = 1;
        var f: usize = 1;
        while (f <= self.max_factor) : (f += 1) {
            const total_regs = self.per_iter_regs * f + self.overhead_regs;
            if (total_regs <= self.max_regs) {
                best_factor = f;
            } else {
                // Since total_regs grows monotonically with f, we can break early.
                break;
            }
        }
        return best_factor;
    }
};

/// Apply `op` to each element of `slice` using a compile‑time unroll factor.
/// The function is pure and works entirely in memory.
///
/// * `T` – element type (known at compile time)
/// * `slice` – mutable slice of `T`
/// * `unroll_factor` – runtime unroll factor (≥1)
/// * `op` – operation to perform on each element
pub fn unrollLoop(comptime T: type, slice: []T, unroll_factor: usize, op: fn (*T) void) void {
    std.debug.assert(unroll_factor >= 1);
    var i: usize = 0;
    // Process full unrolled chunks.
    while (i + unroll_factor <= slice.len) : (i += unroll_factor) {
        var j: usize = 0;
        while (j < unroll_factor) : (j += 1) {
            op(&slice[i + j]);
        }
    }
    // Process any remaining tail elements.
    while (i < slice.len) : (i += 1) {
        op(&slice[i]);
    }
}
