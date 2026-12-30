const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const chains = b.dependency("chains", .{ .target = target, .optimize = optimize });
    const lib = b.addModule("tevm_common", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "chains", .module = chains.module("chains") }},
    });
    const registry = b.addExecutable(.{
        .name = "registry",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tests/registry.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "chains", .module = chains.module("chains") }},
        }),
    });
    b.step("registry", "Build the reference inventory reader").dependOn(&b.addInstallArtifact(registry, .{}).step);
    const tests = b.addTest(.{ .root_module = lib });
    b.step("test", "Check chain lookup and server input").dependOn(&b.addRunArtifact(tests).step);
    b.step("check", "Type-check tests for the target").dependOn(&tests.step);
    const demo = program(b, "network-example", "examples/network.zig", lib);
    b.step("example", "Look up a Tevm network").dependOn(&b.addRunArtifact(demo).step);
    b.installArtifact(demo);
    const fixture = program(b, "network-fixture", "tests/fixture.zig", lib);
    b.step("fixture", "Build the JSON comparison driver").dependOn(&b.addInstallArtifact(fixture, .{}).step);
}

fn program(b: *std.Build, name: []const u8, path: []const u8, lib: *std.Build.Module) *std.Build.Step.Compile {
    return b.addExecutable(.{
        .name = name,
        .root_module = b.createModule(.{
            .root_source_file = b.path(path),
            .target = lib.resolved_target,
            .optimize = lib.optimize,
            .imports = &.{.{ .name = "tevm_common", .module = lib }},
        }),
    });
}
