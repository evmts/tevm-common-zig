//! Compare a bounded set of IDs with the independent registry.
const std = @import("std");
const chains = @import("chains");

pub fn main(init: std.process.Init) !void {
    const a = init.arena.allocator();
    var buf: [4096]u8 = undefined;
    var stream = std.Io.File.stdin().readerStreaming(init.io, &buf);
    const data = try stream.interface.allocRemaining(a, .limited(1024 * 1024));
    const ids = try std.json.parseFromSliceLeaky([]const u64, a, data, .{});
    const out = std.Io.File.stdout();
    for (ids) |id| {
        const network = chains.getChainById(id) orelse {
            try out.writeStreamingAll(init.io, "null\n");
            continue;
        };
        const line = try std.json.Stringify.valueAlloc(a, .{
            .name = network.name,
            .symbol = network.native_currency.symbol,
        }, .{});
        try out.writeStreamingAll(init.io, line);
        try out.writeStreamingAll(init.io, "\n");
    }
}
