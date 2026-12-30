//! JSON Lines output for the trusted reference comparison only.
const std = @import("std");
const common = @import("tevm_common");

const Case = union(enum) {
    numeric: u64,
    server: []const u8,
    named: struct { profile: common.Profile, key: []const u8 },
};

pub fn main(init: std.process.Init) !void {
    const a = init.arena.allocator();
    var buf: [4096]u8 = undefined;
    var stream = std.Io.File.stdin().readerStreaming(init.io, &buf);
    const data = try stream.interface.allocRemaining(a, .limited(2 * 1024 * 1024));
    const inputs = try std.json.parseFromSliceLeaky([]const Case, a, data, .{});
    const out = std.Io.File.stdout();
    for (inputs) |input| {
        var scratch: common.NameBuffer = undefined;
        const result: ?common.Network = switch (input) {
            .numeric => |id| common.getCommonByChainId(id),
            .server => |text| common.resolveServerChain(text, &scratch) catch null,
            .named => |call| common.named(call.profile, call.key),
        };
        const line = try std.json.Stringify.valueAlloc(a, result, .{});
        try out.writeStreamingAll(init.io, line);
        try out.writeStreamingAll(init.io, "\n");
    }
}
