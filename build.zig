const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const beelding = b.dependency("beelding", .{ .target = target, .optimize = optimize });
    const dvui = b.dependency("dvui", .{ .target = target, .optimize = optimize, .backend = .sdl3 });

    const exe = b.addExecutable(.{
        .name = "budge",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "beelding", .module = beelding.module("beelding") },
                .{ .name = "dvui", .module = dvui.module("dvui_sdl3") },
            },
        }),
    });
    b.installArtifact(exe);

    const import_exe = b.addExecutable(.{
        .name = "budge-import",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/import.zig"),
            .target = target,
            .optimize = optimize,
            .link_libc = true,
            .imports = &.{
                .{ .name = "beelding", .module = beelding.module("beelding") },
            },
        }),
    });
    b.installArtifact(import_exe);

    const run_cmd = b.addRunArtifact(exe);
    run_cmd.step.dependOn(b.getInstallStep());

    const run_step = b.step("run", "Run the app");
    run_step.dependOn(&run_cmd.step);
}
