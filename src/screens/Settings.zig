const Settings = @This();

const dvui = @import("dvui");

const App = @import("../App.zig");
const widgets = @import("../widgets.zig");
const theme = @import("../theme.zig");

pub fn show(_: *Settings, app: *App) void {
    var column = dvui.box(@src(), .{}, .{ .expand = .both });
    defer column.deinit();

    widgets.heading(@src(), "Storage");
    const field = widgets.Field.init(@src(), "Saved on this computer in");
    defer field.deinit();
    widgets.text(@src(), app.path, theme.body, .{});
}
