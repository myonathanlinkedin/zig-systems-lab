const std = @import("std");

pub const Node = struct {
    value: i32,
    next: ?*Node,
};

pub const HazardManager = struct {
    const MAX_THREADS: usize = 4;
    const SLOTS_PER_THREAD: usize = 2;
    const TOTAL_SLOTS: usize = MAX_THREADS * SLOTS_PER_THREAD;
    const RETIRE_THRESHOLD: usize = 8;

    const HazardSlot = struct {
        ptr: std.atomic.Atomic(?*anyopaque) = std.atomic.Atomic(?*anyopaque).init(null),
    };

    const RetireList = struct {
        list: std.ArrayList(*Node),
    };

    slots: [TOTAL_SLOTS]HazardSlot,
    retireLists: [MAX_THREADS]RetireList,
    allocator: *std.mem.Allocator,

    pub fn init(allocator: *std.mem.Allocator) HazardManager {
        var hm = HazardManager{
            .slots = undefined,
            .retireLists = undefined,
            .allocator = allocator,
        };
        // initialise slots
        var i: usize = 0;
        while (i < TOTAL_SLOTS) : (i += 1) {
            hm.slots[i] = HazardSlot{};
        }
        // initialise retire lists
        i = 0;
        while (i < MAX_THREADS) : (i += 1) {
            hm.retireLists[i] = RetireList{
                .list = std.ArrayList(*Node).init(allocator.*),
            };
        }
        return hm;
    }

    // Simple deterministic slot assignment (threadId * SLOTS_PER_THREAD)
    pub fn slotBase(self: *HazardManager, threadId: usize) usize {
        return threadId * SLOTS_PER_THREAD;
    }

    pub fn setHazard(self: *HazardManager, slotIdx: usize, ptr: ?*anyopaque) void {
        self.slots[slotIdx].ptr.store(ptr, .SeqCst);
    }

    pub fn clearHazard(self: *HazardManager, slotIdx: usize) void {
        self.slots[slotIdx].ptr.store(null, .SeqCst);
    }

    pub fn retire(self: *HazardManager, threadId: usize, node: *Node) !void {
        try self.retireLists[threadId].list.append(node);
        if (self.retireLists[threadId].list.items.len >= RETIRE_THRESHOLD) {
            try self.scan(threadId);
        }
    }

    fn scan(self: *HazardManager, threadId: usize) !void {
        // Snapshot all hazard pointers
        var hazards: [TOTAL_SLOTS]?*anyopaque = undefined;
        var i: usize = 0;
        while (i < TOTAL_SLOTS) : (i += 1) {
            hazards[i] = self.slots[i].ptr.load(.SeqCst);
        }

        var newList = std.ArrayList(*Node).init(self.allocator.*);
        defer newList.deinit();

        for (self.retireLists[threadId].list.items) |node| {
            var isHazard = false;
            var j: usize = 0;
            while (j < TOTAL_SLOTS) : (j += 1) {
                if (hazards[j] == node) {
                    isHazard = true;
                    break;
                }
            }
            if (isHazard) {
                try newList.append(node);
            } else {
                self.allocator.destroy(node);
            }
        }

        // Replace old list with the filtered one
        self.retireLists[threadId].list.deinit();
        self.retireLists[threadId].list = newList;
        // Prevent deinit from freeing the retained nodes
        newList = undefined;
    }
};

pub const Stack = struct {
    allocator: *std.mem.Allocator,
    head: std.atomic.Atomic(?*Node) = std.atomic.Atomic(?*Node).init(null),
    hm: *HazardManager,
    threadId: usize, // deterministic identifier for this "thread"

    pub fn init(allocator: *std.mem.Allocator, hm: *HazardManager, threadId: usize) Stack {
        return Stack{
            .allocator = allocator,
            .hm = hm,
            .threadId = threadId,
        };
    }

    pub fn push(self: *Stack, value: i32) !void {
        const node = try self.allocator.create(Node);
        node.* = Node{
            .value = value,
            .next = null,
        };
        while (true) {
            const oldHead = self.head.load(.SeqCst);
            node.next = oldHead;
            if (self.head.cmpxchgStrong(oldHead, node, .SeqCst, .SeqCst)) {
                return;
            }
        }
    }

    pub fn pop(self: *Stack) !?i32 {
        const slotBase = self.hm.slotBase(self.threadId);
        const hazardSlot = slotBase; // use first slot for pop operation
        while (true) {
            const oldHead = self.head.load(.SeqCst);
            if (oldHead == null) {
                self.hm.clearHazard(hazardSlot);
                return null;
            }
            // protect the node
            self.hm.setHazard(hazardSlot, @ptrCast(?*anyopaque, oldHead));
            // re‑load to ensure it wasn't changed after setting hazard
            const verifiedHead = self.head.load(.SeqCst);
            if (verifiedHead != oldHead) continue;
            const next = oldHead.?.next;
            if (self.head.cmpxchgStrong(oldHead, next, .SeqCst, .SeqCst)) {
                // successful pop
                self.hm.clearHazard(hazardSlot);
                const value = oldHead.?.value;
                try self.hm.retire(self.threadId, oldHead.?);
                return value;
            }
        }
    }
};
