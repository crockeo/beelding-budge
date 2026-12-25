const RecurringTransactions = @This();

const std = @import("std");

const dvui = @import("dvui");

const App = @import("../App.zig");
const models = @import("../models.zig");
const Store = @import("../Store.zig");
const widgets = @import("../widgets.zig");

scroll: dvui.ScrollInfo = .{},

pub fn show(self: *RecurringTransactions, app: *App) void {
    var area = dvui.scrollArea(@src(), .{ .scroll_info = &self.scroll, .vertical_bar = .hide }, .{ .expand = .both });
    defer area.deinit();

    widgets.heading(@src(), "Recurring Transactions");
    widgets.gap(@src(), 8);

    const arena = dvui.currentWindow().arena();
    const sorted = arena.dupe(Store.Record(models.Recurring), app.snapshot.recurring) catch return;
    std.mem.sort(Store.Record(models.Recurring), sorted, {}, is_cheaper);
    for (sorted, 0..) |recurring, i| {
        if (app.snapshot.envelope(recurring.value.category_id) == .deleted) {
            continue;
        }
        if (widgets.chip(@src(), i, .{ .title = recurring.value.description, .cents = recurring.value.cents })) {
            app.open(.{ .recurring_transaction = .init(recurring) });
        }
        _ = dvui.spacer(@src(), .{ .id_extra = i, .min_size_content = .height(8) });
    }
    widgets.divider(@src(), .{ .margin = .{ .x = 8, .w = 8, .h = 8 } });
    if (widgets.chip(@src(), 0, .{ .title = "Add Recurring Transaction", .icon = .plus })) {
        app.open(.{ .recurring_transaction = .{} });
    }
}

fn is_cheaper(_: void, a: Store.Record(models.Recurring), b: Store.Record(models.Recurring)) bool {
    return a.value.cents < b.value.cents;
}
