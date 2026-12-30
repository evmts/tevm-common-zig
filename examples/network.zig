const std = @import("std");
const common = @import("tevm_common");

pub fn main() !void {
    const older = common.named(.legacy, "zoraTestnet") orelse return error.MissingExport;
    var scratch: common.NameBuffer = undefined;
    const current = try common.resolveServerChain("999", &scratch);
    std.debug.print("{d}: {s} / {s}\n", .{ older.id, older.name, current.name });
}
