const std = @import("std");

const dvui = @import("dvui");

const money = @import("money.zig");

pub fn amount(cents: i64) []const u8 {
    return money.format(dvui.currentWindow().arena(), cents) catch "$?";
}

pub fn signed_amount(cents: i64) []const u8 {
    if (cents >= 0) {
        return amount(cents);
    }
    return std.fmt.allocPrint(dvui.currentWindow().arena(), "+{s}", .{amount(-cents)}) catch "+$?";
}

pub fn header(src: std.builtin.SourceLocation, title: []const u8, back_label: ?[]const u8) bool {
    var line = dvui.box(src, .{ .dir = .horizontal }, .{ .expand = .horizontal, .padding = .all(4) });
    defer line.deinit();

    const clicked = if (back_label) |label|
        dvui.buttonIcon(@src(), label, dvui.entypo.chevron_left, .{}, .{}, .{ .gravity_y = 0.5 })
    else
        false;
    dvui.labelNoFmt(@src(), title, .{}, .{ .font = .theme(.heading), .gravity_y = 0.5 });
    if (clicked) {
        dvui.refresh(null, @src(), null);
    }
    return clicked;
}

pub const Row = struct {
    title: []const u8,
    detail: []const u8 = "",
    value: []const u8 = "",
    value_detail: []const u8 = "",
    selected: bool = false,
};

pub fn row(src: std.builtin.SourceLocation, index: usize, content: Row) bool {
    var button: dvui.ButtonWidget = undefined;
    button.init(src, .{}, .{
        .id_extra = index,
        .expand = .horizontal,
        .style = if (content.selected) .highlight else .window,
        .margin = .all(2),
    });
    defer button.deinit();
    button.processEvents();
    button.drawBackground();
    defer button.drawFocus();

    var line = dvui.box(@src(), .{ .dir = .horizontal }, .{ .expand = .horizontal });
    defer line.deinit();

    const text = button.style();
    const small = text.override(.{ .font = dvui.Font.theme(.body).larger(-3), .padding = .{ .x = 6, .w = 6 } });
    {
        var right = dvui.box(@src(), .{}, .{ .gravity_x = 1, .gravity_y = 0.5 });
        defer right.deinit();
        dvui.labelNoFmt(@src(), content.value, .{}, text.override(.{ .gravity_x = 1, .padding = .{ .x = 6, .w = 6 } }));
        if (content.value_detail.len > 0) {
            dvui.labelNoFmt(@src(), content.value_detail, .{}, small.override(.{ .gravity_x = 1 }));
        }
    }
    {
        var left = dvui.box(@src(), .{}, .{ .expand = .horizontal, .gravity_y = 0.5 });
        defer left.deinit();
        dvui.labelNoFmt(@src(), content.title, .{}, text.override(.{ .padding = .{ .x = 6, .w = 6 } }));
        if (content.detail.len > 0) {
            dvui.labelNoFmt(@src(), content.detail, .{}, small);
        }
    }
    return button.clicked();
}

pub fn copy_text(buffer: []u8, text: []const u8) void {
    var end = @min(text.len, buffer.len);
    while (end < text.len and end > 0 and text[end] & 0xc0 == 0x80) {
        end -= 1;
    }
    @memset(buffer, 0);
    @memcpy(buffer[0..end], text[0..end]);
}
