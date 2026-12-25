const Transactions = @This();

const dvui = @import("dvui");

const App = @import("../App.zig");
const transaction_list = @import("../transaction_list.zig");

scroll: dvui.ScrollInfo = .{},

pub fn show(self: *Transactions, app: *App) void {
    var area = dvui.scrollArea(@src(), .{ .scroll_info = &self.scroll, .vertical_bar = .hide }, .{ .expand = .both });
    defer area.deinit();
    transaction_list.show(app, &self.scroll, .primary);
}
