const Settings = @This();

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
    if (syncer.problem()) |problem| {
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

    if (syncer.config) |config| {
        const field = widgets.Field.init(@src(), "Syncs through beelding at");
        defer field.deinit();
        widgets.text(@src(), config.uds_path, theme.body, .{});
    } else {
        const field = widgets.Field.init(@src(), "Not set up. Sync is configured in");
        defer field.deinit();
        widgets.text(@src(), syncer.config_path, theme.body, .{});
    }
}
