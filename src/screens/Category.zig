const Category = @This();

const std = @import("std");

const dvui = @import("dvui");
const UUID = @import("beelding").UUID;

const App = @import("../App.zig");
const Form = @import("../Form.zig");
const models = @import("../models.zig");
const Store = @import("../Store.zig");
const theme = @import("../theme.zig");
const transaction_list = @import("../transaction_list.zig");
const widgets = @import("../widgets.zig");

id: ?UUID = null,
name: [128]u8 = @splat(0),
confirming_delete: bool = false,
scroll: dvui.ScrollInfo = .{},

pub fn init(category: Store.Record(models.Category)) Category {
    var self: Category = .{ .id = category.id };
    widgets.copy_text(&self.name, category.value.name);
    return self;
}

pub fn show(self: *Category, app: *App) void {
    if (self.id != null and app.snapshot.envelope(self.id) != .category) {
        app.back();
        return;
    }

    var area = dvui.scrollArea(@src(), .{ .scroll_info = &self.scroll, .vertical_bar = .hide }, .{ .expand = .both });
    defer area.deinit();

    widgets.heading(@src(), "Category");
    self.show_form(app);
    const id = self.id orelse return;
    widgets.gap(@src(), 16);
    transaction_list.show(app, &self.scroll, .{ .category = id });
    if (self.confirming_delete) {
        self.show_confirmation(app, id);
    }
}

fn show_form(self: *Category, app: *App) void {
    var enter_pressed = false;
    {
        const field = widgets.Field.init(@src(), "Name");
        defer field.deinit();
        const entry = widgets.text_entry(@src(), .{ .text = .{ .buffer = &self.name } }, .{});
        defer entry.deinit();
        entry.draw();
        enter_pressed = entry.enter_pressed;
    }
    widgets.gap(@src(), 16);

    const name = std.mem.trim(u8, std.mem.sliceTo(&self.name, 0), " ");
    const buttons = Form.show_buttons(self.id == null, name.len > 0);
    if (buttons.delete) {
        self.confirming_delete = true;
        return;
    }
    if (name.len == 0 or (!buttons.save and !enter_pressed)) {
        return;
    }

    const arena = dvui.currentWindow().arena();
    const result = if (self.id) |id|
        app.store.rename_category(arena, app.io, id, name)
    else
        app.store.create_category(arena, app.io, name);
    if (app.succeeded(result)) {
        app.back();
    }
}

fn show_confirmation(self: *Category, app: *App, id: UUID) void {
    const width = @min(640, dvui.windowRect().w);
    var modal = dvui.floatingWindow(@src(), .{
        .modal = true,
        .modal_alpha = 26,
        .open_flag = &self.confirming_delete,
        .resize = .none,
    }, .{
        .margin = .{},
        .border = .all(1),
        .padding = .all(16),
        .corners = .round(8),
        .color_border = widgets.faded(0.3),
        .color_text = .{ .color = .black },
        .min_size_content = .{ .w = width - 34 },
        .max_size_content = .width(width - 34),
    });
    defer modal.deinit();
    for (dvui.events()) |*event| {
        if (!event.handled and event.evt == .key and event.evt.key.code == .escape) {
            event.handle(@src(), modal.data());
            self.confirming_delete = false;
        }
    }

    var title = theme.heading;
    title.font.weight = .bold;
    title.font.underline = .{};
    widgets.text(@src(), "Delete Category", title, .{});
    {
        var body = dvui.textLayout(@src(), .{}, .{
            .expand = .horizontal,
            .margin = .{},
            .padding = .{},
            .background = false,
            .font = theme.body.font.withLineHeight(theme.body.line_height / theme.body.font.textHeight()),
        });
        defer body.deinit();
        body.addText("If you delete this category, it and all of its transactions will be hidden.", .{ .color_text = .{ .color = .white } });
    }
    widgets.gap(@src(), 16);

    var row = dvui.box(@src(), .{ .dir = .horizontal }, .{ .expand = .horizontal });
    defer row.deinit();
    if (widgets.button(@src(), .{ .label = "Cancel" }, .{ .expand = .horizontal, .margin = .{ .w = 16 } })) {
        self.confirming_delete = false;
    }
    if (widgets.button(@src(), .{ .label = "Delete", .is_destructive = true }, .{ .expand = .horizontal })) {
        self.confirming_delete = false;
        if (app.succeeded(app.store.delete_category(dvui.currentWindow().arena(), app.io, id))) {
            app.back();
        }
    }
}
