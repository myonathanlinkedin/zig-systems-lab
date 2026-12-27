const std = @import("std");

pub const Opcode = enum(u8) {
    NOP,
    MOV,
    ADD,
    SUB,
    JMP,
    CALL,
    RET,
};

pub const OperandKind = enum(u8) {
    Reg,
    Imm,
};

pub const Operand = struct {
    kind: OperandKind,
    reg: u8,   // valid if kind == Reg
    imm: i64,  // valid if kind == Imm
};

pub const Instruction = struct {
    opcode: Opcode,
    operands: [3]Operand,
    operand_count: u8,
};

pub const LiveRange = struct {
    id: u8,
    start: usize,
    end: usize,
};

pub const AllocatedInstruction = struct {
    instr: Instruction,
    phys_regs: [3]?u8, // mapping from operand index to physical register, null if not a register
};
