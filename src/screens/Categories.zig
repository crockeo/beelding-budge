const Categories = @This();

const std = @import("std");

const dvui = @import("dvui");
const UUID = @import("beelding").UUID;

const App = @import("../App.zig");
const TransactionList = @import("../TransactionList.zig");
const widgets = @import("../widgets.zig");

editing: ?Editing = null,

const Editing = struct {
    id: ?UUID,
    name: [128]u8 = @splat(0),
    list: TransactionList = .{},
    confirming_delete: bool = false,
    wants_focus: bool = true,
};

pub fn show(self: *Categories, app: *App) void {
    if (self.editing) |*editing| {
        if (editing.id == null or app.snapshot.envelope(editing.id) == .category) {
            if (!editing.list.show_editor(app)) {
                self.show_editing(app, editing);
            }
            return;
        }
        self.editing = null;
    }
    self.show_list(app);
}

fn show_list(self: *Categories, app: *App) void {
    _ = widgets.header(@src(), "Categories", null);

    if (dvui.button(@src(), "Add category", .{}, .{ .expand = .horizontal, .gravity_y = 1 })) {
        self.editing = .{ .id = null };
    }

    var scroll = dvui.scrollArea(@src(), .{}, .{ .expand = .both, .style = .window });
    defer scroll.deinit();
    for (app.snapshot.categories, 0..) |category, i| {
        if (category.value.deleted) {
            continue;
        }
        if (widgets.row(@src(), i, .{ .title = category.value.name })) {
            self.editing = .{ .id = category.id, .wants_focus = false };
            widgets.copy_text(&self.editing.?.name, category.value.name);
        }
    }
}

fn show_editing(self: *Categories, app: *App, editing: *Editing) void {
    const title = if (editing.id == null) "Add category" else "Edit category";
    if (widgets.header(@src(), title, "Back")) {
        self.editing = null;
        return;
    }

    const arena = dvui.currentWindow().arena();
    var column = dvui.box(@src(), .{}, .{ .expand = .both, .padding = .all(8) });
    defer column.deinit();

    if (show_name(editing)) |name| {
        const result = if (editing.id) |id|
            app.store.rename_category(arena, app.io, id, name)
        else
            app.store.create_category(arena, app.io, name);
        if (app.succeeded(result)) {
            self.editing = null;
            return;
        }
    }

    const id = editing.id orelse return;
    const label = if (editing.confirming_delete) "Delete it and hide its transactions?" else "Delete";
    if (dvui.button(@src(), label, .{}, .{ .expand = .horizontal, .style = .err })) {
        if (!editing.confirming_delete) {
            editing.confirming_delete = true;
        } else if (app.succeeded(app.store.delete_category(arena, app.io, id))) {
            self.editing = null;
            return;
        }
    }
    editing.list.show(app, .{ .category = id });
}

fn show_name(editing: *Editing) ?[]const u8 {
    var enter_pressed = false;
    {
        const entry = dvui.textEntry(@src(), .{
            .text = .{ .buffer = &editing.name },
            .placeholder = "Name",
        }, .{ .expand = .horizontal });
        defer entry.deinit();
        if (editing.wants_focus) {
            dvui.focusWidget(entry.data().id, null, null);
            editing.wants_focus = false;
        }
        enter_pressed = entry.enter_pressed;
    }

    const name = std.mem.trim(u8, std.mem.sliceTo(&editing.name, 0), " ");
    const clicked = dvui.button(@src(), "Save", .{ .grayed = name.len == 0 }, .{
        .expand = .horizontal,
        .style = .highlight,
    });
    return if ((clicked or enter_pressed) and name.len > 0) name else null;
}
