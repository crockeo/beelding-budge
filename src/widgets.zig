const std = @import("std");

const dvui = @import("dvui");

const money = @import("money.zig");

pub fn amount(cents: i64) []const u8 {
    return money.format(dvui.currentWindow().arena(), cents) catch "$?";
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
