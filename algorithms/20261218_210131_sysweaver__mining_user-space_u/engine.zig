const std = @import("std");
const types = @import("types.zig");

pub const Engine = struct {
    allocator: *std.mem.Allocator,
    root: *types.TrieNode,
    engine: types.MutationEngine,

    pub fn init(allocator: *std.mem.Allocator, prng: *std.rand.Random) !Engine {
        const root = try types.TrieNode.init(allocator);
        const me = types.MutationEngine.init(allocator, prng);
        return Engine{
            .allocator = allocator,
            .root = root,
            .engine = me,
        };
    }

    pub fn deinit(self: *Engine) void {
        types.TrieNode.deinit(self.root, self.allocator);
        self.allocator.destroy(self.root);
    }

    /// Insert a utility name into the internal trie.
    pub fn addUtility(self: *Engine, name: []const u8) !void {
        try types.MutationEngine.insertWord(self.root, name, self.allocator);
    }

    /// Generate mutated inputs based on the stored utilities.
    pub fn fuzzInputs(self: *Engine, max_mutations: usize) ![][]const u8 {
        // Collect stored words by traversing the trie.
        var words = std.ArrayList([]const u8).init(self.allocator);
        defer words.deinit();

        var buffer: [256]u8 = undefined;
        try self.collectWords(self.root, &buffer, 0, &words);
        const word_slice = try words.toOwnedSlice();

        const result = try self.engine.generateMutations(word_slice, max_mutations);
        // Clean up the temporary word slice (the strings themselves are owned by the trie)
        self.allocator.free(word_slice);
        return result;
    }

    fn collectWords(self: *Engine, node: *types.TrieNode, buf: *[256]u8, depth: usize, out: *std.ArrayList([]const u8)) !void {
        if (node.is_end) {
            const slice = buf[0..depth];
            // Duplicate slice into owned memory for later use.
            const owned = try self.allocator.alloc(u8, slice.len);
            std.mem.copy(u8, owned, slice);
            try out.append(owned);
        }
        var i: usize = 0;
        while (i < 256) : (i += 1) {
            if (node.children[i]) |child| {
                buf[depth] = @intCast(u8, i);
                try self.collectWords(child, buf, depth + 1, out);
            }
        }
    }
};
