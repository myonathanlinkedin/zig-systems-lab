const std = @import("std");

pub const Op = enum {
    Add,
    Sub,
    Mul,
    Div,
};

pub const ExprKind = union(enum) {
    Const: f64,
    Var: u8, // variable identifier, 0..255
    BinOp: BinOpData,
};

pub const BinOpData = struct {
    op: Op,
    left: *Expr,
    right: *Expr,
};

pub const Expr = struct {
    kind: ExprKind,
};
