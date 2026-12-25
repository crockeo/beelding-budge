const RecurringTransaction = @This();

const dvui = @import("dvui");
const UUID = @import("beelding").UUID;

const App = @import("../App.zig");
const Form = @import("../Form.zig");
const models = @import("../models.zig");
const Store = @import("../Store.zig");
const transaction_list = @import("../transaction_list.zig");
const widgets = @import("../widgets.zig");

id: ?UUID = null,
form: Form = .{},
scroll: dvui.ScrollInfo = .{},

pub fn init(recurring: Store.Record(models.Recurring)) RecurringTransaction {
    return .{
        .id = recurring.id,
        .form = .init(.{
            .description = recurring.value.description,
            .cents = recurring.value.cents,
            .category_id = recurring.value.category_id,
        }),
    };
}

pub fn show(self: *RecurringTransaction, app: *App) void {
    if (self.id) |id| {
        if (app.snapshot.find_recurring(id) == null) {
            app.back();
            return;
        }
    }

    var area = dvui.scrollArea(@src(), .{ .scroll_info = &self.scroll, .vertical_bar = .hide }, .{ .expand = .both });
    defer area.deinit();

    widgets.heading(@src(), "Recurring Transaction");
    widgets.gap(@src(), 16);
    if (self.form.show(&app.snapshot, self.id == null)) |action| {
        if (app.succeeded(self.apply(app, action))) {
            app.back();
        }
    }
    const id = self.id orelse return;
    widgets.gap(@src(), 16);
    transaction_list.show(app, &self.scroll, .{ .recurring = id });
}

fn apply(self: *RecurringTransaction, app: *App, action: Form.Action) Store.Error!void {
    const arena = dvui.currentWindow().arena();
    const id = self.id orelse return switch (action) {
        .save => |edit| app.store.create_recurring(arena, app.io, .{
            .description = edit.description,
            .cents = edit.cents,
            .category_id = edit.category_id,
            .start_month = app.today.month_of(),
        }),
        .delete => {},
    };
    return switch (action) {
        .save => |edit| app.store.edit_recurring(arena, app.io, id, edit, app.today),
        .delete => app.store.delete_recurring(arena, app.io, id),
    };
}
