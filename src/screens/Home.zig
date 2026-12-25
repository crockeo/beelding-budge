const Home = @This();

const std = @import("std");

const dvui = @import("dvui");
const UUID = @import("beelding").UUID;

const App = @import("../App.zig");
const Form = @import("../Form.zig");
const widgets = @import("../widgets.zig");

form: Form = .{},

pub fn show(self: *Home, app: *App) void {
    if (app.snapshot.envelope(self.form.category_id) != .category) {
        self.form.category_id = null;
    }

    self.show_selected(app);
    self.show_form(app);
    self.show_categories(app);
}

fn show_selected(self: *Home, app: *App) void {
    var column = dvui.box(@src(), .{}, .{ .expand = .horizontal, .padding = .all(24) });
    defer column.deinit();

    const name = switch (app.snapshot.envelope(self.form.category_id)) {
        .category => |category| category.value.name,
        else => "Primary",
    };
    const balance = app.snapshot.balance(app.today, self.form.category_id);
    dvui.labelNoFmt(@src(), name, .{}, .{ .gravity_x = 0.5 });
    dvui.labelNoFmt(@src(), widgets.amount(balance.available_today), .{}, .{
        .font = dvui.Font.theme(.title).withSize(44),
        .gravity_x = 0.5,
    });
    dvui.label(@src(), "{s} remaining this month", .{widgets.amount(balance.remaining_this_month)}, .{
        .gravity_x = 0.5,
    });
}

fn show_categories(self: *Home, app: *App) void {
    var scroll = dvui.scrollArea(@src(), .{}, .{ .expand = .both, .style = .window });
    defer scroll.deinit();

    self.show_category(app, 0, "Primary", null);
    for (app.snapshot.categories, 1..) |category, i| {
        if (!category.value.deleted) {
            self.show_category(app, i, category.value.name, category.id);
        }
    }
}

fn show_category(self: *Home, app: *App, index: usize, name: []const u8, id: ?UUID) void {
    const balance = app.snapshot.balance(app.today, id);
    const arena = dvui.currentWindow().arena();
    if (widgets.row(@src(), index, .{
        .title = name,
        .value = widgets.amount(balance.available_today),
        .value_detail = std.fmt.allocPrint(arena, "{s} this month", .{
            widgets.amount(balance.remaining_this_month),
        }) catch "",
        .selected = app.snapshot.is_in(self.form.category_id, id),
    })) {
        self.form.category_id = id;
    }
}

fn show_form(self: *Home, app: *App) void {
    var padding = dvui.box(@src(), .{}, .{ .expand = .horizontal, .gravity_y = 1, .padding = .all(8) });
    defer padding.deinit();

    const edit = self.form.show(&app.snapshot, "Save") orelse return;
    const arena = dvui.currentWindow().arena();
    if (app.succeeded(app.store.create_transaction(arena, app.io, .{
        .description = edit.description,
        .cents = edit.cents,
        .category_id = edit.category_id,
        .date = app.today,
    }))) {
        self.form = .{ .category_id = self.form.category_id };
    }
}
