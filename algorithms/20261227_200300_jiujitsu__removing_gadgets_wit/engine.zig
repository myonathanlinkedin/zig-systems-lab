const std = @import("std");
const types = @import("types.zig");

pub const EngineError = error{ NoFreeRegisters };

fn compute_live_ranges(instructions: []const types.Instruction) ![]const types.LiveRange {
    const allocator = std.heap.page_allocator;
    var ranges: [256]types.LiveRange = undefined;
    var used: [256]bool = .{false} ** 256;

    // Initialize ranges
    for (ranges) |*r| {
        r.* = types.LiveRange{ .id = 0, .start = std.math.maxInt(usize), .end = 0 };
    }

    for (instructions, 0..) |instr, idx| {
        var reads: [3]u8 = undefined;
        var writes: [3]u8 = undefined;
        var read_count: u8 = 0;
        var write_count: u8 = 0;

        switch (instr.opcode) {
            .NOP, .RET => {},
            .MOV => {
                if (instr.operands[0].kind == .Reg) {
                    writes[write_count] = instr.operands[0].reg;
                    write_count += 1;
                }
                if (instr.operands[1].kind == .Reg) {
                    reads[read_count] = instr.operands[1].reg;
                    read_count += 1;
                }
            },
            .ADD, .SUB => {
                if (instr.operands[0].kind == .Reg) {
                    writes[write_count] = instr.operands[0].reg;
                    write_count += 1;
                }
                if (instr.operands[1].kind == .Reg) {
                    reads[read_count] = instr.operands[1].reg;
                    read_count += 1;
                }
                if (instr.operands[2].kind == .Reg) {
                    reads[read_count] = instr.operands[2].reg;
                    read_count += 1;
                }
            },
            .JMP, .CALL => {},
        }

        for (reads[0..read_count]) |reg| {
            if (!used[reg]) {
                used[reg] = true;
                ranges[reg].id = reg;
                ranges[reg].start = idx;
                ranges[reg].end = idx;
            } else {
                if (idx < ranges[reg].start) ranges[reg].start = idx;
                if (idx > ranges[reg].end) ranges[reg].end = idx;
            }
        }
        for (writes[0..write_count]) |reg| {
            if (!used[reg]) {
                used[reg] = true;
                ranges[reg].id = reg;
                ranges[reg].start = idx;
                ranges[reg].end = idx;
            } else {
                if (idx < ranges[reg].start) ranges[reg].start = idx;
                if (idx > ranges[reg].end) ranges[reg].end = idx;
            }
        }
    }

    var count: usize = 0;
    for (used) |u| {
        if (u) count += 1;
    }

    var result = allocator.alloc(types.LiveRange, count) catch @panic("alloc");
    var pos: usize = 0;
    for (ranges) |r| {
        if (used[r.id]) {
            result[pos] = r;
            pos += 1;
        }
    }
    return result;
}

pub fn linear_scan_register_allocation(instructions: []const types.Instruction, num_phys_regs: u8) ![]const types.AllocatedInstruction {
    const allocator = std.heap.page_allocator;
    const live_ranges = try compute_live_ranges(instructions);
    defer allocator.free(live_ranges);

    var sorted = allocator.alloc(types.LiveRange, live_ranges.len) catch @panic("alloc");
    defer allocator.free(sorted);
    for (live_ranges, 0..) |r, i| {
        sorted[i] = r;
    }
    std.mem.sort(types.LiveRange, sorted, struct {
        fn lessThan(a: types.LiveRange, b: types.LiveRange) bool {
            return a.start < b.start;
        }
    }.lessThan);

    var active: [256]types.LiveRange = undefined;
    var active_count: usize = 0;
    var mapping: [256]?u8 = .{null} ** 256;

    var free_regs: [16]u8 = undefined;
    var free_count: usize = 0;
    for (0..num_phys_regs) |i| {
        free_regs[free_count] = @intCast(u8, i);
        free_count += 1;
    }

    for (sorted, 0..) |range, _| {
        var i: usize = 0;
        while (i < active_count) : (i += 1) {
            if (active[i].end < range.start) {
                const phys = mapping[active[i].id].?;
                free_regs[free_count] = phys;
                free_count += 1;
                active[i] = active[active_count - 1];
                active_count -= 1;
                i -= 1;
            }
        }

        if (free_count == 0) {
            return EngineError.NoFreeRegisters;
        }
        const phys = free_regs[free_count - 1];
        free_count -= 1;
        mapping[range.id] = phys;
        active[active_count] = range;
        active_count += 1;
    }

    var allocated = allocator.alloc(types.AllocatedInstruction, instructions.len) catch @panic("alloc");
    defer allocator.free(allocated);

    for (instructions, 0..) |instr, i| {
        var phys_regs: [3]?u8 = .{null} ** 3;
        for (0..instr.operand_count) |op_idx| {
            const op = instr.operands[op_idx];
            if (op.kind == .Reg) {
                phys_regs[op_idx] = mapping[op.reg];
            }
        }
        allocated[i] = types.AllocatedInstruction{ .instr = instr, .phys_regs = phys_regs };
    }

    return allocated;
}

pub fn detect_gadgets(allocated: []const types.AllocatedInstruction) bool {
    for (allocated, 0..) |alloc_instr, idx| {
        const instr = alloc_instr.instr;
        var writes: [3]u8 = undefined;
        var write_count: u8 = 0;

        switch (instr.opcode) {
            .NOP, .RET => {},
            .MOV => {
                if (instr.operands[0].kind == .Reg) {
                    writes[write_count] = instr.operands[0].reg;
                    write_count += 1;
                }
            },
            .ADD, .SUB => {
                if (instr.operands[0].kind == .Reg) {
                    writes[write_count] = instr.operands[0].reg;
                    write_count += 1;
                }
            },
            .JMP, .CALL => {},
        }

        for (writes[0..write_count]) |reg| {
            for (allocated[idx
);

}
}
}
