const Home = @This();

const std = @import("std");

const dvui = @import("dvui");

const App = @import("../App.zig");
const Form = @import("../Form.zig");
const money = @import("../money.zig");
const theme = @import("../theme.zig");
const widgets = @import("../widgets.zig");

form: Form = .{},

pub fn show(self: *Home, app: *App) void {
    if (app.snapshot.envelope(self.form.category_id) != .category) {
        self.form.category_id = null;
    }
    self.show_balance(app);
    self.show_form(app);
}

fn show_balance(self: *Home, app: *App) void {
    var area = dvui.box(@src(), .{}, .{ .expand = .both });
    defer area.deinit();
    var column = dvui.box(@src(), .{}, .{ .gravity_x = 0.5, .gravity_y = 0.5 });
    defer column.deinit();

    const arena = dvui.currentWindow().arena();
    const balance = app.snapshot.balance(app.today, self.form.category_id);
    const name = switch (app.snapshot.envelope(self.form.category_id)) {
        .category => |category| category.value.name,
        else => "Primary",
    };
    widgets.text(@src(), name, theme.balance_name, .{ .gravity_x = 0.5 });
    widgets.gap(@src(), 8);
    widgets.text(
        @src(),
        money.format(arena, balance.available_today) catch "$?",
        if (dvui.windowRect().w < 640) theme.balance_narrow else theme.balance,
        .{ .gravity_x = 0.5 },
    );
    widgets.gap(@src(), 8);
    const remaining = money.format(arena, balance.remaining_this_month) catch "$?";
    widgets.text(
        @src(),
        std.fmt.allocPrint(arena, "{s} remaining this month.", .{remaining}) catch "",
        theme.balance_detail,
        .{ .gravity_x = 0.5 },
    );
}

fn show_form(self: *Home, app: *App) void {
    var column = dvui.box(@src(), .{}, .{
        .expand = .horizontal,
        .border = .all(1),
        .corners = .round(8),
        .color_border = .{ .color = theme.line },
    });
    defer column.deinit();

    var enter_pressed = self.form.show_amount(.{ .padding = .all(8) });
    widgets.divider(@src(), .{});
    {
        var row = dvui.box(@src(), .{ .dir = .horizontal, .equal_space = true }, .{ .expand = .horizontal });
        defer row.deinit();
        {
            var left = dvui.box(@src(), .{}, .{ .expand = .both });
            defer left.deinit();
            enter_pressed = self.form.show_description("Merchant", .{ .padding = .all(8) }) or enter_pressed;
        }
        {
            var right = dvui.box(@src(), .{ .dir = .horizontal }, .{ .expand = .both });
            defer right.deinit();
            widgets.divider(@src(), .{ .expand = .vertical });
            widgets.category_select(@src(), &app.snapshot, &self.form.category_id, .{ .padding = .all(8) });
        }
    }
    widgets.divider(@src(), .{});

    const edit = if (self.form.cents == 0) null else self.form.edit();
    const clicked = widgets.button(@src(), .{ .label = "Save", .is_enabled = edit != null }, .{
        .expand = .horizontal,
        .border = .{},
        .corners = .{ .tl = .square, .tr = .square, .br = .round(7), .bl = .round(7) },
    });
    if (!clicked and !enter_pressed) {
        return;
    }

    const value = edit orelse return;
    if (app.succeeded(app.store.create_transaction(dvui.currentWindow().arena(), app.io, .{
        .description = value.description,
        .cents = value.cents,
        .category_id = value.category_id,
        .date = app.today,
    }))) {
        self.form = .{ .category_id = self.form.category_id };
    }
}
