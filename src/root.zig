//! Tevm network identifiers and display fields. No RPC or chain execution.
const std = @import("std");
const chains = @import("chains");

pub const Profile = enum { workspace, legacy, patched };
pub const max_safe_id: u64 = (1 << 53) - 1;

/// A projected network. The label of an unregistered server ID uses caller storage.
pub const Network = struct {
    id: u64,
    name: []const u8,
    symbol: []const u8,
};

const Entry = struct {
    id: u64,
    name: ?[]const u8 = null,
    symbol: ?[]const u8 = null,

    fn network(self: Entry) Network {
        // Every missing field was compared against the pinned registry by the generator.
        const base = chains.getChainById(self.id);
        return .{
            .id = self.id,
            .name = self.name orelse base.?.name,
            .symbol = self.symbol orelse base.?.native_currency.symbol,
        };
    }
};

const Alias = struct { key: []const u8, index: usize };
const Catalog = struct {
    records: []const Entry,
    canonical_count: usize,
    workspace: []const Alias,
    legacy: []const Alias,
    patched: []const Alias,

    fn aliases(self: Catalog, profile: Profile) []const Alias {
        return switch (profile) {
            .workspace => self.workspace,
            .legacy => self.legacy,
            .patched => self.patched,
        };
    }
};
const catalog: Catalog = @import("catalog.zon");

/// Canonical workspace lookup. Unknown, zero and out-of-range IDs return null.
/// Strings borrow immutable storage for the lifetime of the program.
pub fn getCommonByChainId(id: u64) ?Network {
    var low: usize = 0;
    var high = catalog.canonical_count;
    while (low < high) {
        const mid = low + (high - low) / 2;
        const entry = catalog.records[mid];
        if (id < entry.id) {
            high = mid;
        } else if (id > entry.id) {
            low = mid + 1;
        } else return entry.network();
    }
    return null;
}

/// Exact export name in a specific package. Does not canonicalize by ID.
pub fn named(profile: Profile, key: []const u8) ?Network {
    const entries = catalog.aliases(profile);
    var low: usize = 0;
    var high = entries.len;
    while (low < high) {
        const mid = low + (high - low) / 2;
        const alias = entries[mid];
        switch (std.mem.order(u8, key, alias.key)) {
            .lt => high = mid,
            .gt => low = mid + 1,
            .eq => return catalog.records[alias.index].network(),
        }
    }
    return null;
}

/// Decimal spelling accepted by the workspace CLI after ECMAScript trimming.
/// Zero is valid server input, although it has no canonical network.
pub fn parseServerId(input: []const u8) error{InvalidChainId}!u64 {
    var remaining = input;
    var value: u64 = 0;
    var state: enum { leading, digits, trailing } = .leading;
    while (remaining.len != 0) {
        const n = std.unicode.utf8ByteSequenceLength(remaining[0]) catch return error.InvalidChainId;
        if (n > remaining.len) return error.InvalidChainId;
        const cp = std.unicode.utf8Decode(remaining[0..n]) catch return error.InvalidChainId;
        remaining = remaining[n..];
        switch (cp) {
            9...13, 32, 0xa0, 0x1680, 0x2000...0x200a, 0x2028, 0x2029, 0x202f, 0x205f, 0x3000, 0xfeff => {
                if (state == .digits) state = .trailing;
            },
            '0'...'9' => {
                if (state == .trailing or (state == .digits and value == 0)) return error.InvalidChainId;
                state = .digits;
                // The prior value fits 53 bits, so neither operation can overflow u64.
                value = value * 10 + (cp - '0');
                if (value > max_safe_id) return error.InvalidChainId;
            },
            else => return error.InvalidChainId,
        }
    }
    return if (state == .leading) error.InvalidChainId else value;
}

pub const NameBuffer = [21]u8;

/// Resolve as the Tevm server does. Keep scratch alive and unchanged while
/// reading the returned name for an ID outside the canonical workspace set.
pub fn resolveServerChain(input: []const u8, scratch: *NameBuffer) error{InvalidChainId}!Network {
    const id = try parseServerId(input);
    if (getCommonByChainId(id)) |network| return network;
    return .{
        .id = id,
        .name = std.fmt.bufPrint(scratch, "ZEVM {d}", .{id}) catch unreachable,
        .symbol = named(.workspace, "tevmDefault").?.symbol,
    };
}

test "all generated references resolve and every search domain is sorted" {
    const expect = std.testing.expect;
    var previous: u64 = 0;
    for (catalog.records[0..catalog.canonical_count]) |entry| {
        try expect(previous < entry.id and entry.id <= max_safe_id);
        try std.testing.expectEqualDeep(entry.network(), getCommonByChainId(entry.id).?);
        previous = entry.id;
    }
    for ([_]Profile{ .workspace, .legacy, .patched }) |profile| {
        var last: []const u8 = "";
        for (catalog.aliases(profile)) |alias| {
            try expect(std.mem.lessThan(u8, last, alias.key));
            try expect(alias.index < catalog.records.len);
            const network = named(profile, alias.key).?;
            try std.testing.expectEqualDeep(catalog.records[alias.index].network(), network);
            last = alias.key;
        }
    }
}

test "ID equality does not imply equivalent named exports" {
    const zora = named(.legacy, "zoraTestnet").?;
    try std.testing.expectEqual(999, zora.id);
    try std.testing.expectEqualStrings("Zora Goerli Testnet", zora.name);
    try std.testing.expectEqualStrings("HyperEVM", getCommonByChainId(zora.id).?.name);
    try std.testing.expect(named(.workspace, "Mainnet") == null);
    try std.testing.expect(named(.legacy, "") == null);
    try std.testing.expect(named(.patched, "toString") == null);
}

test "the legacy default and the workspace default stay distinct" {
    try std.testing.expectEqual(31337, named(.workspace, "tevmDefault").?.id);
    for ([_]Profile{ .legacy, .patched }) |profile| {
        const network = named(profile, "tevmDefault").?;
        try std.testing.expectEqual(900, network.id);
        try std.testing.expectEqualStrings("tevm-devnet", network.name);
    }
    try std.testing.expectEqualStrings("Foundry", getCommonByChainId(31337).?.name);
}

test "unknown and unsafe numeric lookups" {
    for ([_]u64{ 0, max_safe_id, max_safe_id + 1, std.math.maxInt(u64) }) |id|
        try std.testing.expect(getCommonByChainId(id) == null);
    try std.testing.expectEqual(2716446429837000, getCommonByChainId(2716446429837000).?.id);
}

test "safe integer and whitespace boundaries" {
    try std.testing.expectEqual(max_safe_id, try parseServerId("\u{feff}9007199254740991\u{a0}"));
    try std.testing.expectEqual(0, try parseServerId("\r\n0\t  "));
    for ([_][]const u8{ "", " ", "00", "0 0", "01", "+1", "-1", "1.0", "1e1", "1_0", "9007199254740992", "０", "1\u{85}", "\xff", "1\xe0", "\xe0\x80\x80" }) |s|
        try std.testing.expectError(error.InvalidChainId, parseServerId(s));
}

test "unknown IDs borrow only their caller's buffer" {
    var first: NameBuffer = undefined;
    var second: NameBuffer = undefined;
    const zero = try resolveServerChain("0", &first);
    const large = try resolveServerChain("9007199254740991", &second);
    try std.testing.expectEqualStrings("ZEVM 0", zero.name);
    try std.testing.expectEqualStrings("ZEVM 9007199254740991", large.name);
    try std.testing.expectEqualStrings("ETH", large.symbol);
    try std.testing.expect(zero.name.ptr == first[0..].ptr);
    try std.testing.expect(large.name.ptr == second[0..].ptr);
    @memset(&first, 0xa5);
    const sentinel = first;
    const eth = try resolveServerChain(" 1 ", &first);
    try std.testing.expectEqualStrings("Ethereum", eth.name);
    try std.testing.expectEqualSlices(u8, &sentinel, &first);
    try std.testing.expectError(error.InvalidChainId, resolveServerChain("-2", &first));
    try std.testing.expectEqualSlices(u8, &sentinel, &first);
}
