const std = @import("std");
const types = @import("types.zig");

pub const Scheduler = struct {
    const CoreCount = 2;
    const TaskDeque = types.Deque(types.Task, 4); // capacity = 16

    deques: [CoreCount]TaskDeque,

    pub fn init() Scheduler {
        var self: Scheduler = undefined;
        inline for (0..CoreCount) |i| {
            self.deques[i] = TaskDeque.init();
        }
        return self;
    }

    // Submit a task to a specific core (normally core 0 is the producer).
    pub fn submit(self: *Scheduler, core_id: usize, task: types.Task) bool {
        std.debug.assert(core_id < CoreCount);
        return self.deques[core_id].pushBottom(&self.deques[core_id], task);
    }

    // Execute one step for a given core: try local pop, otherwise try to steal.
    pub fn step(self: *Scheduler, core_id: usize) ?types.Task {
        std.debug.assert(core_id < CoreCount);
        // Try local work first.
        if (self.deques[core_id].popBottom(&self.deques[core_id])) |task| {
            return task;
        }
        // Attempt to steal from the other core.
        const victim = (core_id + 1) % CoreCount;
        return self.deques[victim].stealTop(&self.deques[victim]);
    }

    // For testing: total remaining tasks across both deques.
    pub fn remaining(self: *Scheduler) usize {
        var sum: usize = 0;
        inline for (0..CoreCount) |i| {
            sum += self.deques[i].size(&self.deques[i]);
        }
        return sum;
    }
};
