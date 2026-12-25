const Categories = @This();

const dvui = @import("dvui");

const App = @import("../App.zig");
const widgets = @import("../widgets.zig");

scroll: dvui.ScrollInfo = .{},

pub fn show(self: *Categories, app: *App) void {
    var area = dvui.scrollArea(@src(), .{ .scroll_info = &self.scroll, .vertical_bar = .hide }, .{ .expand = .both });
    defer area.deinit();

    widgets.heading(@src(), "Categories");
    widgets.gap(@src(), 8);
    for (app.snapshot.categories, 0..) |category, i| {
        if (category.value.deleted) {
            continue;
        }
        if (widgets.chip(@src(), i, .{ .title = category.value.name })) {
            app.open(.{ .category = .init(category) });
        }
        _ = dvui.spacer(@src(), .{ .id_extra = i, .min_size_content = .height(8) });
    }
    widgets.divider(@src(), .{ .margin = .{ .x = 8, .w = 8, .h = 8 } });
    if (widgets.chip(@src(), 0, .{ .title = "Add Category", .icon = .plus })) {
        app.open(.{ .category = .{} });
    }
}
