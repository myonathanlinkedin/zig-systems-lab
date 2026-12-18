const std = @import("std");

pub const TrieNode = struct {
    is_end: bool,
    children: [256]?*TrieNode,

    pub fn init(allocator: *std.mem.Allocator) !*TrieNode {
        var node = try allocator.create(TrieNode);
        node.* = TrieNode{
            .is_end = false,
            .children = .{null} ** 256,
        };
        return node;
    }

    pub fn deinit(node: *TrieNode, allocator: *std.mem.Allocator) void {
        var i: usize = 0;
        while (i < 256) : (i += 1) {
            if (node.children[i]) |child| {
                TrieNode.deinit(child, allocator);
                allocator.destroy(child);
            }
        }
    }
};

pub const MutationEngine = struct {
    allocator: *std.mem.Allocator,
    prng: *std.rand.Random,

    pub fn init(allocator: *std.mem.Allocator, prng: *std.rand.Random) MutationEngine {
        return MutationEngine{
            .allocator = allocator,
            .prng = prng,
        };
    }

    /// Insert a word into the trie. Returns error if allocation fails.
    pub fn insertWord(root: *TrieNode, word: []const u8, allocator: *std.mem.Allocator) !void {
        var node = root;
        for (word) |c| {
            const idx = @intCast(usize, c);
            if (node.children[idx] == null) {
                node.children[idx] = try TrieNode.init(allocator);
            }
            node = node.children[idx].?;
        }
        node.is_end = true;
    }

    /// Generate a single mutated version of `word`.
    fn mutateWord(self: *MutationEngine, word: []const u8) ![]u8 {
        // printable ASCII range 32..126 inclusive
        const printable_start: u8 = 32;
        const printable_end: u8 = 126;
        const action = self.prng.intRange(usize, 0, 3); // 0=subst,1=del,2=ins

        if (word.len == 0) {
            // For empty input, only insertion makes sense
            const ch = self.prng.intRange(u8, printable_start, printable_end + 1);
            var buf = try self.allocator.alloc(u8, 1);
            buf[0] = ch;
            return buf;
        }

        switch (action) {
            0 => { // substitution
                const pos = self.prng.intRange(usize, 0, word.len);
                const ch = self.prng.intRange(u8, printable_start, printable_end + 1);
                var buf = try self.allocator.alloc(u8, word.len);
                std.mem.copy(u8, buf, word);
                buf[pos] = ch;
                return buf;
            },
            1 => { // deletion (only if length > 1)
                if (word.len == 1) {
                    // fallback to substitution
                    return self.mutateWord(word);
                }
                const pos = self.prng.intRange(usize, 0, word.len);
                var buf = try self.allocator.alloc(u8, word.len - 1);
                var dst: usize = 0;
                var i: usize = 0;
                while (i < word.len) : (i += 1) {
                    if (i == pos) continue;
                    buf[dst] = word[i];
                    dst += 1;
                }
                return buf;
            },
            else => { // insertion
                const pos = self.prng.intRange(usize, 0, word.len + 1);
                const ch = self.prng.intRange(u8, printable_start, printable_end + 1);
                var buf = try self.allocator.alloc(u8, word.len + 1);
                var src: usize = 0;
                var dst: usize = 0;
                while (dst < buf.len) : (dst += 1) {
                    if (dst == pos) {
                        buf[dst] = ch;
                    } else {
                        buf[dst] = word[src];
                        src += 1;
                    }
                }
                return buf;
            },
        }
    }

    /// Produce up to `max_mutations` mutated strings from the supplied list of words.
    pub fn generateMutations(self: *MutationEngine, words: []const []const u8, max_mutations: usize) ![][]const u8 {
        var list = std.ArrayList([]const u8).init(self.allocator);
        defer list.deinit();

        var i: usize = 0;
        while (i < max_mutations) : (i += 1) {
            const src_word = words[self.prng.intRange(usize, 0, words.len)];
            const mutated = try self.mutateWord(src_word);
            try list.append(mutated);
        }
        return try list.toOwnedSlice();
    }
};
