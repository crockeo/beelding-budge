const Settings = @This();

const std = @import("std");

const dvui = @import("dvui");

const App = @import("../App.zig");
const widgets = @import("../widgets.zig");
const theme = @import("../theme.zig");

pub fn show(_: *Settings, app: *App) void {
    var scroll = dvui.scrollArea(@src(), .{}, .{ .expand = .both, .background = false });
    defer scroll.deinit();

    show_storage(app);
    widgets.gap(@src(), 16);
    show_sync(app);
}

fn show_storage(app: *App) void {
    widgets.heading(@src(), "Storage");
    const field = widgets.Field.init(@src(), "Saved on this computer in");
    defer field.deinit();
    widgets.text(@src(), app.path, theme.body, .{});
}

fn show_sync(app: *App) void {
    const syncer = &app.syncer;

    widgets.heading(@src(), "Sync");
    if (syncer.problem) |problem| {
        const field = widgets.Field.init(@src(), "Problem");
        defer field.deinit();
        var layout = dvui.textLayout(@src(), .{}, .{
            .expand = .horizontal,
            .background = false,
            .margin = .{},
            .padding = .{},
            .font = theme.body.font.withLineHeight(theme.body.line_height / theme.body.font.textHeight()),
        });
        defer layout.deinit();
        layout.addText(problem, .{});
    }

    if (syncer.public_key) |public_key| {
        const field = widgets.Field.init(@src(), "This computer's key");
        defer field.deinit();
        var row = dvui.box(@src(), .{ .dir = .horizontal }, .{ .expand = .horizontal });
        defer row.deinit();
        if (widgets.button(@src(), .{ .label = "Copy" }, .{ .gravity_x = 1 })) {
            dvui.clipboardTextSet(public_key);
            dvui.toast(@src(), .{ .message = "Copied." });
        }
        const shortened = std.fmt.allocPrint(dvui.currentWindow().arena(), "ssh-ed25519 ...{s}", .{
            public_key[public_key.len - 12 ..],
        }) catch public_key;
        widgets.text(@src(), shortened, theme.body, .{ .gravity_y = 0.5 });
    }

    if (syncer.devices.len == 0) {
        const field = widgets.Field.init(@src(), "Other devices are listed in");
        defer field.deinit();
        widgets.text(@src(), syncer.config_path, theme.body, .{});
    }
    for (syncer.devices, 0..) |*device, i| {
        var item = dvui.box(@src(), .{}, .{ .id_extra = i, .expand = .horizontal });
        defer item.deinit();
        const field = widgets.Field.init(@src(), if (device.is_connected.load(.acquire)) "Connected" else "Not connected");
        defer field.deinit();
        widgets.text(@src(), device.name, theme.body, .{});
    }
}
