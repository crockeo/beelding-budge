const Form = @This();

const std = @import("std");

const dvui = @import("dvui");
const UUID = @import("beelding").UUID;

const money = @import("money.zig");
const Store = @import("Store.zig");

amount: [32]u8 = @splat(0),
description: [256]u8 = @splat(0),
category_id: ?UUID = null,
is_income: bool = false,
wants_focus: bool = true,

pub fn init(arena: std.mem.Allocator, value: Store.Edit) error{OutOfMemory}!Form {
    var self: Form = .{ .category_id = value.category_id, .is_income = value.cents < 0 };
    copy_text(&self.amount, try money.format(arena, @intCast(@abs(value.cents))));
    copy_text(&self.description, value.description);
    return self;
}

pub fn edit(self: *const Form) ?Store.Edit {
    const cents = money.parse(std.mem.sliceTo(&self.amount, 0)) orelse return null;
    const description = std.mem.trim(u8, std.mem.sliceTo(&self.description, 0), " ");
    if (cents == 0 or description.len == 0) {
        return null;
    }
    return .{
        .description = description,
        .cents = if (self.is_income) -cents else cents,
        .category_id = self.category_id,
    };
}

pub fn show(self: *Form, snapshot: *const Store.Snapshot, save_label: []const u8) ?Store.Edit {
    var column = dvui.box(@src(), .{}, .{ .expand = .horizontal });
    defer column.deinit();

    var enter_pressed = false;
    {
        var row = dvui.box(@src(), .{ .dir = .horizontal }, .{ .expand = .horizontal });
        defer row.deinit();

        const kinds = [_][]const u8{ "Spending", "Income" };
        var kind: usize = @intFromBool(self.is_income);
        if (dvui.dropdown(@src(), &kinds, .{ .choice = &kind }, .{}, .{ .gravity_y = 0.5 })) {
            self.is_income = kind == 1;
        }

        const amount = dvui.textEntry(@src(), .{
            .text = .{ .buffer = &self.amount },
            .placeholder = "$0.00",
        }, .{ .expand = .horizontal });
        defer amount.deinit();
        if (self.wants_focus) {
            dvui.focusWidget(amount.data().id, null, null);
            self.wants_focus = false;
        }
        enter_pressed = amount.enter_pressed;
    }
    {
        const description = dvui.textEntry(@src(), .{
            .text = .{ .buffer = &self.description },
            .placeholder = "Description",
        }, .{ .expand = .horizontal });
        defer description.deinit();
        enter_pressed = enter_pressed or description.enter_pressed;
    }
    self.show_category(snapshot) catch dvui.labelNoFmt(@src(), "Out of memory", .{}, .{});

    const result = self.edit();
    const clicked = dvui.button(@src(), save_label, .{ .grayed = result == null }, .{
        .expand = .horizontal,
        .style = .highlight,
    });
    return if (clicked or enter_pressed) result else null;
}

fn show_category(self: *Form, snapshot: *const Store.Snapshot) error{OutOfMemory}!void {
    const arena = dvui.currentWindow().arena();
    var names = std.ArrayList([]const u8).empty;
    var ids = std.ArrayList(?UUID).empty;
    try names.append(arena, "Primary");
    try ids.append(arena, null);

    var selected: usize = 0;
    for (snapshot.categories) |category| {
        if (category.value.deleted) {
            continue;
        }
        if (snapshot.is_in(self.category_id, category.id)) {
            selected = ids.items.len;
        }
        try names.append(arena, category.value.name);
        try ids.append(arena, category.id);
    }

    if (dvui.dropdown(@src(), names.items, .{ .choice = &selected }, .{}, .{ .expand = .horizontal })) {
        self.category_id = ids.items[selected];
    }
}

fn copy_text(buffer: []u8, text: []const u8) void {
    var end = @min(text.len, buffer.len);
    while (end < text.len and end > 0 and text[end] & 0xc0 == 0x80) {
        end -= 1;
    }
    @memset(buffer, 0);
    @memcpy(buffer[0..end], text[0..end]);
}
