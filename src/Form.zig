const Form = @This();

const std = @import("std");

const dvui = @import("dvui");
const Options = dvui.Options;
const UUID = @import("beelding").UUID;

const money = @import("money.zig");
const Store = @import("Store.zig");
const widgets = @import("widgets.zig");

cents: i64 = 0,
is_income: bool = false,
description: [256]u8 = @splat(0),
category_id: ?UUID = null,

pub const Action = union(enum) {
    save: Store.Edit,
    delete,
};

pub fn init(value: Store.Edit) Form {
    var self: Form = .{
        .cents = @intCast(@abs(value.cents)),
        .is_income = value.cents < 0,
        .category_id = value.category_id,
    };
    widgets.copy_text(&self.description, value.description);
    return self;
}

pub fn edit(self: *const Form) ?Store.Edit {
    const description = std.mem.trim(u8, std.mem.sliceTo(&self.description, 0), " ");
    if (description.len == 0) {
        return null;
    }
    return .{
        .description = description,
        .cents = if (self.is_income) -self.cents else self.cents,
        .category_id = self.category_id,
    };
}

pub fn show(self: *Form, snapshot: *const Store.Snapshot, is_new: bool) ?Action {
    var column = dvui.box(@src(), .{}, .{ .expand = .horizontal });
    defer column.deinit();

    var enter_pressed = false;
    {
        const field = widgets.Field.init(@src(), "Description");
        defer field.deinit();
        enter_pressed = self.show_description("", .{});
    }
    widgets.gap(@src(), 16);
    {
        const field = widgets.Field.init(@src(), "Amount");
        defer field.deinit();
        enter_pressed = self.show_amount(.{}) or enter_pressed;
    }
    widgets.gap(@src(), 16);
    {
        const field = widgets.Field.init(@src(), "Category");
        defer field.deinit();
        widgets.category_select(@src(), snapshot, &self.category_id, .{});
    }
    widgets.gap(@src(), 16);

    const result = self.edit();
    const buttons = show_buttons(is_new, result != null);
    if (buttons.delete) {
        return .delete;
    }
    if (buttons.save or enter_pressed) {
        return .{ .save = result orelse return null };
    }
    return null;
}

pub fn show_amount(self: *Form, opts: Options) bool {
    var row = dvui.box(@src(), .{ .dir = .horizontal }, .{ .expand = .horizontal });
    defer row.deinit();
    {
        var sign: dvui.ButtonWidget = undefined;
        sign.init(@src(), .{ .draw_focus = widgets.shows_focus }, (Options{
            .margin = .{},
            .padding = .{},
            .background = false,
            .label = .{ .text = if (self.is_income) "Income" else "Spending" },
        }).override(opts).override(.{ .expand = .vertical }));
        defer sign.deinit();
        sign.processEvents();
        widgets.icon(@src(), if (self.is_income) .plus else .minus, 16, .{ .gravity_y = 0.5 });
        sign.drawFocus();
        if (sign.clicked()) {
            self.is_income = !self.is_income;
        }
    }

    const arena = dvui.currentWindow().arena();
    var buffer: [64]u8 = undefined;
    widgets.copy_text(&buffer, money.format(arena, self.cents) catch "");
    const entry = widgets.text_entry(@src(), .{ .text = .{ .buffer = &buffer } }, opts);
    defer entry.deinit();
    if (entry.text_changed) {
        for (entry.textGet()) |byte| {
            if (byte == '-') {
                self.is_income = !self.is_income;
            }
        }
        self.cents = money.parse_digits(entry.textGet());
        entry.textSet(money.format(arena, self.cents) catch "", false);
    }
    const selection = entry.textLayout.selection;
    if (selection.empty()) {
        selection.moveCursor(entry.len, false);
    }
    entry.draw();
    return entry.enter_pressed;
}

pub fn show_description(self: *Form, placeholder: []const u8, opts: Options) bool {
    const entry = widgets.text_entry(@src(), .{
        .text = .{ .buffer = &self.description },
        .placeholder = placeholder,
    }, opts.override(.{ .color_text = widgets.faded(if (self.description[0] == 0) 0.77 else 1) }));
    defer entry.deinit();
    entry.draw();
    return entry.enter_pressed;
}

pub fn show_buttons(is_new: bool, can_save: bool) struct { save: bool, delete: bool } {
    var row = dvui.box(@src(), .{ .dir = .horizontal }, .{ .expand = .horizontal });
    defer row.deinit();

    const delete = !is_new and widgets.button(@src(), .{
        .label = "Delete",
        .is_destructive = true,
    }, .{ .expand = .horizontal, .margin = .{ .w = 16 } });
    const save = widgets.button(@src(), .{
        .label = if (is_new) "Create" else "Save",
        .is_enabled = can_save,
    }, .{ .expand = .horizontal });
    return .{ .save = save, .delete = delete };
}
