const std = @import("std");
const types = @import("types.zig");
const engine = @import("engine.zig");

pub fn main() !void {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const allocator = &arena.allocator;

    var prng = std.rand.DefaultPrng.init(0xDEADBEEF);
    var rng = prng.random();

    // Fixed variable count for tests.
    const varCount: u8 = 4;

    // Simple deterministic variable lookup table.
    var varValues: [256]f64 = undefined;
    for (varValues) |*slot, i| {
        slot.* = @intToFloat(f64, i) + 1.0; // value = index + 1
    }
    const varLookup = fn (id: u8) f64 {
        return varValues[id];
    };

    // Run a battery of randomized tests.
    const testIterations = 200;
    var i: usize = 0;
    while (i < testIterations) : (i += 1) {
        const expr = try engine.randomExpr(allocator, &rng, 4, varCount);
        const simplified = try engine.simplify(allocator, expr);

        // Verify semantic equivalence.
        const originalVal = engine.evaluate(expr, varLookup);
        const simplifiedVal = engine.evaluate(simplified, varLookup);
        std.debug.assert(originalVal == simplifiedVal);

        // Verify node count does not increase.
        const originalCount = engine.nodeCount(expr);
        const simplifiedCount = engine.nodeCount(simplified);
        std.debug.assert(simplifiedCount <= originalCount);

        // Edge case: ensure no division by zero occurred during evaluation.
        // (Our generator may produce division; we guard against zero in evaluate.)
    }

    // Additional deterministic edge‑case tests.

    // 1. Constant folding.
    const constExpr = try allocator.create(types.Expr);
    constExpr.* = types.Expr{
        .kind = types.ExprKind{
            .BinOp = types.BinOpData{
                .op = .Add,
                .left = try allocator.create(types.Expr).then(|c| {
                    c.* = types.Expr{ .kind = types.ExprKind{ .Const = 3.5 } };
                    return c;
                }),
                .right = try allocator.create(types.Expr).then(|c| {
                    c.* = types.Expr{ .kind = types.ExprKind{ .Const = 2.5 } };
                    return c;
                }),
            },
        },
    };
    const folded = try engine.simplify(allocator, constExpr);
    std.debug.assert(folded.kind == .Const);
    std.debug.assert(folded.kind.Const == 6.0);
    std.debug.assert(engine.nodeCount(folded) == 1);

    // 2. Algebraic simplification: x * 1 => x
    const varX = try allocator.create(types.Expr);
    varX.* = types.Expr{ .kind = types.ExprKind{ .Var = 0 } };
    const oneConst = try allocator.create(types.Expr);
    oneConst.* = types.Expr{ .kind = types.ExprKind{ .Const = 1.0 } };
    const mulExpr = try allocator.create(types.Expr);
    mulExpr.* = types.Expr{
        .kind = types.ExprKind{
            .BinOp = types.BinOpData{
                .op = .Mul,
                .left = varX,
                .right = oneConst,
            },
        },
    };
    const simplifiedMul = try engine.simplify(allocator, mulExpr);
    std.debug.assert(simplifiedMul.kind == .Var);
    std.debug.assert(simplifiedMul.kind.Var == 0);
    std.debug.assert(engine.nodeCount(simplifiedMul) == 1);

    // 3. Algebraic simplification: 0 * (any) => 0
    const zeroConst = try allocator.create(types.Expr);
    zeroConst.* = types.Expr{ .kind = types.ExprKind{ .Const = 0.0 } };
    const anyExpr = try allocator.create(types.Expr);
    anyExpr.* = types.Expr{
        .kind = types.ExprKind{
            .BinOp = types.BinOpData{
                .op = .Add,
                .left = varX,
                .right = oneConst,
            },
        },
    };
    const mulZero = try allocator.create(types.Expr);
    mulZero.* = types.Expr{
        .kind = types.ExprKind{
            .BinOp = types.BinOpData{
                .op = .Mul,
                .left = zeroConst,
                .right = anyExpr,
            },
        },
    };
    const simplifiedZero = try engine.simplify(allocator, mulZero);
    std.debug.assert(simplifiedZero.kind == .Const);
    std.debug.assert(simplifiedZero.kind.Const == 0.0);
    std.debug.assert(engine.nodeCount(simplifiedZero) == 1);

    // All assertions passed.
    std.debug.print("All tests passed.\\n", .{});
}
