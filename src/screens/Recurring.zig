const Recurring = @This();

const dvui = @import("dvui");
const UUID = @import("beelding").UUID;

const App = @import("../App.zig");
const Form = @import("../Form.zig");
const TransactionList = @import("../TransactionList.zig");
const widgets = @import("../widgets.zig");

editing: ?Editing = null,

const Editing = struct {
    id: ?UUID,
    form: Form,
    list: TransactionList = .{},
};

pub fn show(self: *Recurring, app: *App) void {
    if (self.editing) |*editing| {
        if (editing.id == null or exists(app, editing.id.?)) {
            if (!editing.list.show_editor(app)) {
                self.show_editing(app, editing);
            }
            return;
        }
        self.editing = null;
    }
    self.show_list(app);
}

fn exists(app: *const App, id: UUID) bool {
    for (app.snapshot.recurring) |recurring| {
        if (recurring.id.eql(id)) {
            return true;
        }
    }
    return false;
}

fn show_list(self: *Recurring, app: *App) void {
    _ = widgets.header(@src(), "Recurring", null);

    if (dvui.button(@src(), "Add recurring transaction", .{}, .{ .expand = .horizontal, .gravity_y = 1 })) {
        self.editing = .{ .id = null, .form = .{} };
    }

    var scroll = dvui.scrollArea(@src(), .{}, .{ .expand = .both, .style = .window });
    defer scroll.deinit();
    for (app.snapshot.recurring, 0..) |recurring, i| {
        const value = recurring.value;
        if (app.snapshot.envelope(value.category_id) == .deleted) {
            continue;
        }
        if (widgets.row(@src(), i, .{
            .title = value.description,
            .detail = app.category_name(value.category_id),
            .value = widgets.signed_amount(value.cents),
            .value_detail = "every month",
        })) {
            const form = Form.init(dvui.currentWindow().arena(), .{
                .description = value.description,
                .cents = value.cents,
                .category_id = value.category_id,
            }) catch continue;
            self.editing = .{ .id = recurring.id, .form = form };
        }
    }
}

fn show_editing(self: *Recurring, app: *App, editing: *Editing) void {
    const title = if (editing.id == null) "Add recurring transaction" else "Edit recurring transaction";
    if (widgets.header(@src(), title, "Back")) {
        self.editing = null;
        return;
    }

    const arena = dvui.currentWindow().arena();
    var column = dvui.box(@src(), .{}, .{ .expand = .both, .padding = .all(8) });
    defer column.deinit();

    if (editing.form.show(&app.snapshot, "Save")) |edit| {
        const result = if (editing.id) |id|
            app.store.edit_recurring(arena, app.io, id, edit, app.today)
        else
            app.store.create_recurring(arena, app.io, .{
                .description = edit.description,
                .cents = edit.cents,
                .category_id = edit.category_id,
                .start_month = app.today.month_of(),
            });
        if (app.succeeded(result)) {
            self.editing = null;
            return;
        }
    }

    const id = editing.id orelse return;
    if (dvui.button(@src(), "Delete", .{}, .{ .expand = .horizontal, .style = .err })) {
        if (app.succeeded(app.store.delete_recurring(arena, app.io, id))) {
            self.editing = null;
            return;
        }
    }
    editing.list.show(app, .{ .recurring = id });
}
