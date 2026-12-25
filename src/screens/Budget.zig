const Budget = @This();

const dvui = @import("dvui");

const App = @import("../App.zig");
const widgets = @import("../widgets.zig");

pub fn show(_: *Budget, app: *App) void {
    var column = dvui.box(@src(), .{}, .{ .expand = .both });
    defer column.deinit();

    widgets.heading(@src(), "Budget");
    widgets.gap(@src(), 8);
    if (widgets.chip(@src(), 0, .{
        .title = "Categories",
        .details = &.{"Manage ways to group your transactions."},
        .detail_opacity = 0.3,
    })) {
        app.open(.{ .categories = .{} });
    }
    widgets.gap(@src(), 8);
    if (widgets.chip(@src(), 0, .{
        .title = "Recurring Transactions",
        .details = &.{"Model expected monthly transactions."},
        .detail_opacity = 0.3,
    })) {
        app.open(.{ .recurring_transactions = .{} });
    }
    widgets.gap(@src(), 8);
    if (widgets.chip(@src(), 0, .{
        .title = "Transactions",
        .details = &.{"See a ledger of transactions."},
        .detail_opacity = 0.3,
    })) {
        app.open(.{ .transactions = .{} });
    }
}
