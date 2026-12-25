const std = @import("std");

const dvui = @import("dvui");
const Options = dvui.Options;
const SourceLocation = std.builtin.SourceLocation;
const UUID = @import("beelding").UUID;

const money = @import("money.zig");
const Store = @import("Store.zig");
const theme = @import("theme.zig");

pub var shows_focus: bool = false;

pub fn text(src: SourceLocation, string: []const u8, style: theme.Text, opts: Options) void {
    const space = (style.line_height - style.font.textHeight()) / 2;
    dvui.labelNoFmt(src, string, .{}, (Options{
        .font = style.font,
        .padding = .{ .y = space, .h = space },
    }).override(opts));
}

pub fn heading(src: SourceLocation, string: []const u8) void {
    text(src, string, theme.heading, .{ .color_text = faded(0.5) });
}

pub fn icon(src: SourceLocation, which: theme.Icon, size: f32, opts: Options) void {
    const width = size * @min(1, which.aspect);
    const height = size / @max(1, which.aspect);
    dvui.icon(src, which.name, which.tvg, .{}, (Options{
        .min_size_content = .{ .w = width, .h = height },
        .padding = .{
            .x = (size - width) / 2,
            .y = (size - height) / 2,
            .w = (size - width) / 2,
            .h = (size - height) / 2,
        },
    }).override(opts));
}

pub fn gap(src: SourceLocation, size: f32) void {
    _ = dvui.spacer(src, .{ .min_size_content = .all(size) });
}

pub fn divider(src: SourceLocation, opts: Options) void {
    _ = dvui.separator(src, (Options{ .expand = .horizontal, .color_fill = .{ .color = theme.line } }).override(opts));
}

pub const Button = struct {
    label: []const u8,
    is_destructive: bool = false,
    is_enabled: bool = true,
};

pub fn button(src: SourceLocation, content: Button, opts: Options) bool {
    const base: dvui.Color = if (content.is_destructive) .fromHex("#ff6467") else .white;
    const opacity: f32 = if (content.is_enabled) 1 else 0.5;
    const label_color: dvui.Color = if (content.is_destructive) theme.destructive_text else .white;

    var widget: dvui.ButtonWidget = undefined;
    widget.init(src, .{ .draw_focus = shows_focus }, (Options{
        .margin = .{},
        .border = .all(1),
        .padding = .all(8),
        .corners = .round(8),
        .tab_index = if (content.is_enabled) null else 0,
        .color_fill = .{ .color = base.opacity(0) },
        .color_fill_hover = .{ .color = base.opacity(0.1) },
        .color_fill_press = .{ .color = base.opacity(0.05) },
        .color_border = if (content.is_destructive) .{ .color = theme.destructive_line } else faded(0.3),
    }).override(opts));
    defer widget.deinit();
    if (content.is_enabled) {
        widget.processEvents();
    }
    widget.drawBackground();
    text(@src(), content.label, theme.body, .{
        .gravity_x = 0.5,
        .gravity_y = 0.5,
        .color_text = .{ .color = label_color.opacity(opacity) },
    });
    widget.drawFocus();
    return widget.clicked();
}

pub const Chip = struct {
    title: []const u8,
    details: []const []const u8 = &.{},
    detail_opacity: f32 = 0.5,
    cents: ?i64 = null,
    icon: theme.Icon = .chevron_right,
};

pub fn chip(src: SourceLocation, index: usize, content: Chip) bool {
    var widget: dvui.ButtonWidget = undefined;
    widget.init(src, .{ .draw_focus = shows_focus }, .{
        .id_extra = index,
        .expand = .horizontal,
        .margin = .{},
        .border = .all(1),
        .padding = .{ .x = 8, .y = 4, .w = 8, .h = 4 },
        .corners = .round(4),
        .color_fill = faded(0),
        .color_fill_hover = faded(0.1),
        .color_fill_press = faded(0.05),
        .color_border = faded(0),
    });
    defer widget.deinit();
    widget.processEvents();
    if (widget.hover) {
        widget.data().options.color_border = .{ .color = theme.line };
    }
    widget.drawBackground();
    defer widget.drawFocus();

    var row = dvui.box(@src(), .{ .dir = .horizontal }, .{ .expand = .both });
    defer row.deinit();
    {
        var right = dvui.box(@src(), .{ .dir = .horizontal }, .{ .gravity_x = 1, .gravity_y = 0.5 });
        defer right.deinit();
        if (content.cents) |cents| {
            const amount = money.format_accounting(dvui.currentWindow().arena(), cents) catch "$?";
            text(@src(), amount, theme.amount, .{});
        }
        icon(@src(), content.icon, 16, .{ .gravity_y = 0.5 });
    }
    {
        var left = dvui.box(@src(), .{}, .{ .expand = .horizontal, .gravity_y = 0.5 });
        defer left.deinit();
        text(@src(), content.title, theme.body, .{});
        for (content.details, 0..) |detail, i| {
            text(@src(), detail, theme.detail, .{
                .id_extra = i,
                .margin = .{ .y = if (i == 0) 0 else 4 },
                .color_text = faded(content.detail_opacity),
            });
        }
    }
    return widget.clicked();
}

pub fn chip_height(detail_count: usize) f32 {
    return switch (detail_count) {
        0 => 34,
        else => |count| 30 + 20 * @as(f32, @floatFromInt(count)),
    };
}

pub fn nav_button(src: SourceLocation, which: theme.Icon, label: []const u8) bool {
    var widget: dvui.ButtonWidget = undefined;
    widget.init(src, .{ .draw_focus = shows_focus }, .{
        .expand = .horizontal,
        .margin = .{},
        .padding = .{},
        .background = false,
        .label = .{ .text = label },
    });
    defer widget.deinit();
    widget.processEvents();
    {
        var column = dvui.box(@src(), .{}, .{ .expand = .horizontal });
        defer column.deinit();
        icon(@src(), which, 18, .{ .gravity_x = 0.5 });
        text(@src(), label, theme.body, .{ .gravity_x = 0.5 });
    }
    widget.drawFocus();
    return widget.clicked();
}

pub const Field = struct {
    column: *dvui.BoxWidget,

    pub fn init(src: SourceLocation, label: []const u8) Field {
        const column = dvui.box(src, .{}, .{ .expand = .horizontal, .padding = .{ .y = 8 } });
        text(@src(), label, theme.detail, .{ .color_text = faded(0.3) });
        return .{ .column = column };
    }

    pub fn deinit(self: Field) void {
        divider(@src(), .{ .margin = .{ .y = 8 } });
        self.column.deinit();
    }
};

pub fn text_entry(src: SourceLocation, init_opts: dvui.TextEntryWidget.InitOptions, opts: Options) *dvui.TextEntryWidget {
    const padding = opts.paddingGet();
    const height = theme.body.font.textHeight();
    const space = (theme.body.line_height - height) / 2;
    const entry = dvui.widgetAlloc(dvui.TextEntryWidget);
    entry.init(src, init_opts, (Options{
        .expand = .horizontal,
        .font = theme.body.font,
        .margin = .{},
        .border = .{},
        .background = false,
        .theme = &theme.without_focus_ring,
        .min_size_content = .{ .w = 40, .h = height },
        .max_size_content = .height(height),
    }).override(opts).override(.{
        .padding = .{
            .x = padding.x,
            .y = padding.y + space,
            .w = padding.w,
            .h = padding.h + space,
        },
    }));
    entry.processEvents();
    return entry;
}

pub fn category_select(
    src: SourceLocation,
    snapshot: *const Store.Snapshot,
    category_id: *?UUID,
    opts: Options,
) void {
    var name: []const u8 = "Primary";
    var selected: usize = 0;
    var count: usize = 1;
    for (snapshot.categories) |category| {
        if (category.value.deleted) {
            continue;
        }
        if (snapshot.is_in(category_id.*, category.id)) {
            name = category.value.name;
            selected = count;
        }
        count += 1;
    }

    var was_escaped = false;
    defer if (was_escaped) {
        dvui.focusWidget(null, dvui.subwindowCurrentId(), null);
    };

    var dropdown: dvui.DropdownWidget = undefined;
    dropdown.init(src, .{ .selected_index = selected }, (Options{
        .expand = .horizontal,
        .margin = .{},
        .padding = .{},
        .background = false,
        .font = theme.body.font,
        .theme = if (shows_focus) null else &theme.without_focus_ring,
        .label = .{ .text = "Category" },
    }).override(opts));
    defer dropdown.deinit();
    {
        var row = dvui.box(@src(), .{ .dir = .horizontal }, .{ .expand = .both });
        defer row.deinit();
        dvui.icon(@src(), "Choose", dvui.entypo.chevron_small_down, .{}, .{
            .min_size_content = .{ .h = 20 },
            .gravity_x = 1,
            .gravity_y = 0.5,
        });
        text(@src(), name, theme.body, .{});
    }

    if (!dropdown.dropped()) {
        return;
    }
    for (dvui.events()) |*event| {
        if (event.evt == .key and event.evt.key.code == .escape) {
            was_escaped = true;
        }
    }
    if (dropdown.addChoiceLabel("Primary")) {
        category_id.* = null;
    }
    for (snapshot.categories) |category| {
        if (!category.value.deleted and dropdown.addChoiceLabel(category.value.name)) {
            category_id.* = category.id;
        }
    }
}

pub fn faded(opacity: f32) dvui.ColorOrGradient {
    return .{ .color = dvui.Color.white.opacity(opacity) };
}

pub fn copy_text(buffer: []u8, string: []const u8) void {
    var end = @min(string.len, buffer.len);
    while (end < string.len and end > 0 and string[end] & 0xc0 == 0x80) {
        end -= 1;
    }
    @memset(buffer, 0);
    @memcpy(buffer[0..end], string[0..end]);
}
