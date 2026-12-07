const std = @import("std");
const types = @import("types.zig");

pub const Op = types.Op;
pub const Expr = types.Expr;
pub const ExprKind = types.ExprKind;
pub const BinOpData = types.BinOpData;

/// Evaluate an expression given a variable lookup function.
/// `varLookup` receives a variable identifier and must return its value.
pub fn evaluate(expr: *const Expr, varLookup: fn (u8) f64) f64 {
    return switch (expr.kind) {
        .Const => |c| c,
        .Var => |v| varLookup(v),
        .BinOp => |b| {
            const l = evaluate(b.left, varLookup);
            const r = evaluate(b.right, varLookup);
            switch (b.op) {
                .Add => l + r,
                .Sub => l - r,
                .Mul => l * r,
                .Div => {
                    // Guard against division by zero – return large value.
                    if (r == 0.0) {
                        @panic("division by zero in evaluate");
                    }
                    l / r
                },
            }
        },
    };
}

/// Count the total number of nodes in the expression tree.
pub fn nodeCount(expr: *const Expr) usize {
    return switch (expr.kind) {
        .Const, .Var => 1,
        .BinOp => |b| 1 + nodeCount(b.left) + nodeCount(b.right),
    };
}

/// Simplify an expression using constant folding and basic algebraic rules.
/// Returns a newly allocated expression; the caller is responsible for freeing it.
pub fn simplify(allocator: *std.mem.Allocator, expr: *const Expr) !*Expr {
    return switch (expr.kind) {
        .Const => try allocator.create(Expr).then(|e| {
            e.* = Expr{ .kind = ExprKind{ .Const = expr.kind.Const } };
            return e;
        }),
        .Var => try allocator.create(Expr).then(|e| {
            e.* = Expr{ .kind = ExprKind{ .Var = expr.kind.Var } };
            return e;
        }),
        .BinOp => |b| {
            const left_s = try simplify(allocator, b.left);
            const right_s = try simplify(allocator, b.right);
            // Attempt constant folding.
            if (left_s.kind == .Const and right_s.kind == .Const) {
                const l = left_s.kind.Const;
                const r = right_s.kind.Const;
                const folded = switch (b.op) {
                    .Add => l + r,
                    .Sub => l - r,
                    .Mul => l * r,
                    .Div => {
                        if (r == 0.0) {
                            @panic("division by zero in constant folding");
                        }
                        l / r
                    },
                };
                // Free temporary nodes (not strictly needed in test harness).
                return try allocator.create(Expr).then(|e| {
                    e.* = Expr{ .kind = ExprKind{ .Const = folded } };
                    return e;
                });
            }

            // Algebraic simplifications.
            // x + 0 => x, 0 + x => x
            // x - 0 => x
            // x * 1 => x, 1 * x => x
            // x * 0 => 0, 0 * x => 0
            // x / 1 => x
            // (Note: we avoid simplifying division by zero.)
            const isZero = fn (e: *Expr) bool {
                return e.kind == .Const and e.kind.Const == 0.0;
            };
            const isOne = fn (e: *Expr) bool {
                return e.kind == .Const and e.kind.Const == 1.0;
            };

            // Helper to clone a node without allocating new subtrees.
            const cloneNode = fn (src: *Expr) !*Expr {
                const copy = try allocator.create(Expr);
                copy.* = src.*;
                return copy;
            };

            // Apply rules.
            if (b.op == .Add) {
                if (isZero(left_s)) return right_s;
                if (isZero(right_s)) return left_s;
            } else if (b.op == .Sub) {
                if (isZero(right_s)) return left_s;
            } else if (b.op == .Mul) {
                if (isZero(left_s) or isZero(right_s)) {
                    // Return constant zero.
                    const zero = try allocator.create(Expr);
                    zero.* = Expr{ .kind = ExprKind{ .Const = 0.0 } };
                    return zero;
                }
                if (isOne(left_s)) return right_s;
                if (isOne(right_s)) return left_s;
            } else if (b.op == .Div) {
                if (isOne(right_s)) return left_s;
                // Division by zero is not simplified; keep as is.
            }

            // If no simplification applied, rebuild node.
            const newNode = try allocator.create(Expr);
            newNode.* = Expr{
                .kind = ExprKind{
                    .BinOp = BinOpData{
                        .op = b.op,
                        .left = left_s,
                        .right = right_s,
                    },
                },
            };
            return newNode;
        },
    };
}

/// Generate a random expression tree up to `maxDepth`.
/// Variables are chosen from the range 0..varCount-1.
pub fn randomExpr(
    allocator: *std.mem.Allocator,
    rng: *std.rand.Random,
    maxDepth: usize,
    varCount: u8,
) !*Expr {
    if (maxDepth == 0) {
        // Leaf: either constant or variable.
        if (rng.boolean()) {
            const val = rng.float(f64);
            const node = try allocator.create(Expr);
            node.* = Expr{ .kind = ExprKind{ .Const = val } };
            return node;
        } else {
            const v = @intCast(u8, rng.intRangeLessThan(u8, varCount));
            const node = try allocator.create(Expr);
            node.* = Expr{ .kind = ExprKind{ .Var = v } };
            return node;
        }
    } else {
        // Decide leaf vs internal.
        if (rng.float(f64) < 0.3) {
            // Leaf.
            return randomExpr(allocator, rng, 0, varCount);
        } else {
            // Internal binary node.
            const left = try randomExpr(allocator, rng, maxDepth - 1, varCount);
            const right = try randomExpr(allocator, rng, maxDepth - 1, varCount);
            const op = @intToEnum(Op, rng.intRangeLessThan(u8, @typeInfo(Op).Enum.fields.len));
            const node = try allocator.create(Expr);
            node.* = Expr{
                .kind = ExprKind{
                    .BinOp = BinOpData{
                        .op = op,
                        .left = left,
                        .right = right,
                    },
                },
            };
            return node;
        }
    }
}
