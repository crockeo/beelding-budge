const TransactionList = @This();

const std = @import("std");

const dvui = @import("dvui");
const UUID = @import("beelding").UUID;

const App = @import("App.zig");
const Form = @import("Form.zig");
const Month = @import("Month.zig");
const models = @import("models.zig");
const widgets = @import("widgets.zig");

editing: ?Editing = null,
month: ?Month = null,

const Editing = struct {
    id: UUID,
    form: Form,
};

pub const Filter = union(enum) {
    all,
    category: UUID,
    recurring: UUID,

    fn matches(self: Filter, app: *const App, transaction: models.Transaction) bool {
        return switch (self) {
            .all => app.snapshot.envelope(transaction.category_id) != .deleted,
            .category => |id| app.snapshot.is_in(transaction.category_id, id),
            .recurring => |id| if (transaction.recurring_id) |recurring_id| recurring_id.eql(id) else false,
        };
    }
};

pub fn show_editor(self: *TransactionList, app: *App) bool {
    const editing = if (self.editing) |*editing| editing else return false;
    for (app.snapshot.transactions) |transaction| {
        if (transaction.id.eql(editing.id)) {
            break;
        }
    } else {
        self.editing = null;
        return false;
    }

    if (widgets.header(@src(), "Edit transaction", "Back")) {
        self.editing = null;
        return true;
    }

    const arena = dvui.currentWindow().arena();
    var column = dvui.box(@src(), .{}, .{ .expand = .both, .padding = .all(8) });
    defer column.deinit();
    if (editing.form.show(&app.snapshot, "Save")) |edit| {
        if (app.succeeded(app.store.edit_transaction(arena, app.io, editing.id, edit))) {
            self.editing = null;
            return true;
        }
    }
    if (dvui.button(@src(), "Delete", .{}, .{ .expand = .horizontal, .style = .err })) {
        if (app.succeeded(app.store.delete_transaction(arena, app.io, editing.id))) {
            self.editing = null;
        }
    }
    return true;
}

pub fn show(self: *TransactionList, app: *App, filter: Filter) void {
    const current_month = app.today.month_of();
    const month = self.month orelse current_month;
    if (filter != .recurring) {
        self.show_month(month, current_month);
    }

    var scroll = dvui.scrollArea(@src(), .{}, .{ .expand = .both, .style = .window });
    defer scroll.deinit();

    var is_empty = true;
    for (app.snapshot.transactions, 0..) |transaction, i| {
        const value = transaction.value;
        if (filter != .recurring and value.date.month_of().order(month) != .eq) {
            continue;
        }
        if (!filter.matches(app, value)) {
            continue;
        }
        is_empty = false;
        self.show_transaction(app, i, transaction.id, value);
    }
    if (is_empty) {
        dvui.labelNoFmt(@src(), "No transactions", .{}, .{ .gravity_x = 0.5, .padding = .all(24) });
    }
}

fn show_month(self: *TransactionList, month: Month, current_month: Month) void {
    var row = dvui.box(@src(), .{ .dir = .horizontal }, .{ .expand = .horizontal });
    defer row.deinit();

    if (dvui.buttonIcon(@src(), "Previous month", dvui.entypo.chevron_left, .{}, .{}, .{ .gravity_y = 0.5 })) {
        self.month = month.previous();
    }
    const is_current = month.order(current_month) != .lt;
    if (dvui.buttonIcon(@src(), "Next month", dvui.entypo.chevron_right, .{ .grayed = is_current }, .{}, .{
        .gravity_x = 1,
        .gravity_y = 0.5,
    }) and !is_current) {
        self.month = if (month.next().order(current_month) == .eq) null else month.next();
    }
    dvui.label(@src(), "{s} {d}", .{ month.name(), month.year }, .{ .gravity_x = 0.5, .gravity_y = 0.5 });
}

fn show_transaction(
    self: *TransactionList,
    app: *App,
    index: usize,
    id: UUID,
    transaction: models.Transaction,
) void {
    const arena = dvui.currentWindow().arena();
    if (!widgets.row(@src(), index, .{
        .title = transaction.description,
        .detail = std.fmt.allocPrint(arena, "{s} {d}, {d} · {s}", .{
            transaction.date.month_of().name()[0..3],
            transaction.date.day,
            transaction.date.year,
            app.category_name(transaction.category_id),
        }) catch "",
        .value = widgets.signed_amount(transaction.cents),
    })) {
        return;
    }
    const form = Form.init(arena, .{
        .description = transaction.description,
        .cents = transaction.cents,
        .category_id = transaction.category_id,
    }) catch return;
    self.editing = .{ .id = id, .form = form };
}
