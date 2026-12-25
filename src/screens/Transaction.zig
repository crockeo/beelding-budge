const Transaction = @This();

const dvui = @import("dvui");
const UUID = @import("beelding").UUID;

const App = @import("../App.zig");
const Form = @import("../Form.zig");
const models = @import("../models.zig");
const Store = @import("../Store.zig");
const widgets = @import("../widgets.zig");

id: UUID,
form: Form,
scroll: dvui.ScrollInfo = .{},

pub fn init(transaction: Store.Record(models.Transaction)) Transaction {
    return .{
        .id = transaction.id,
        .form = .init(.{
            .description = transaction.value.description,
            .cents = transaction.value.cents,
            .category_id = transaction.value.category_id,
        }),
    };
}

pub fn show(self: *Transaction, app: *App) void {
    if (app.snapshot.find_transaction(self.id) == null) {
        app.back();
        return;
    }

    var area = dvui.scrollArea(@src(), .{ .scroll_info = &self.scroll, .vertical_bar = .hide }, .{ .expand = .both });
    defer area.deinit();

    widgets.heading(@src(), "Transaction");
    const action = self.form.show(&app.snapshot, false) orelse return;
    const arena = dvui.currentWindow().arena();
    if (app.succeeded(switch (action) {
        .save => |edit| app.store.edit_transaction(arena, app.io, self.id, edit),
        .delete => app.store.delete_transaction(arena, app.io, self.id),
    })) {
        app.back();
    }
}
