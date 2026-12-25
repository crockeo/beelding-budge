const dvui = @import("dvui");
const Color = dvui.Color;
const Font = dvui.Font;

pub const background: Color = .fromHex("#27272a");
pub const line: Color = .fromHex("#52525c");
pub const destructive_line: Color = Color.fromHex("#ffa2a2").opacity(0.5);
pub const destructive_text: Color = .fromHex("#ffe2e2");

pub const Text = struct {
    font: Font,
    line_height: f32,
};

pub const body: Text = .{ .font = .find(.{ .family = "Sans16", .size = 12 }), .line_height = 24 };
pub const heading: Text = .{ .font = .find(.{ .family = "Sans18", .size = 13 }), .line_height = 28 };
pub const small: Text = .{ .font = .find(.{ .family = "Sans14", .size = 11 }), .line_height = 20 };
pub const detail: Text = .{ .font = .find(.{ .family = "SansOblique12", .size = 9 }), .line_height = 16 };
pub const amount: Text = .{ .font = .find(.{ .family = "Serif", .size = 12 }), .line_height = 24 };
pub const balance: Text = .{ .font = .find(.{ .family = "SerifDisplay", .size = 44 }), .line_height = 60 };
pub const balance_narrow: Text = .{ .font = .find(.{ .family = "SerifDisplay", .size = 27 }), .line_height = 40 };
pub const balance_name: Text = .{ .font = .find(.{ .family = "SerifItalic", .size = 10 }), .line_height = 20 };
pub const balance_detail: Text = .{ .font = .find(.{ .family = "Serif", .size = 10 }), .line_height = 20 };

pub const theme: dvui.Theme = .{
    .name = "Budge",
    .dark = true,
    .focus = .white,
    .fill = background,
    .fill_hover = .fromHex("#3f3f46"),
    .fill_press = .fromHex("#3f3f46"),
    .text = .white,
    .border = line,
    .highlight = .{ .fill = .fromHex("#3f3f46") },
    .font_body = body.font,
    .font_heading = heading.font,
    .font_title = heading.font,
    .font_mono = body.font,
    .corner = .round(4),
    .embedded_fonts = &.{
        .{ .family = Font.array("Sans14"), .bytes = @embedFile("assets/fonts/Sans14.ttf") },
        .{ .family = Font.array("Sans16"), .bytes = @embedFile("assets/fonts/Sans16.ttf") },
        .{ .family = Font.array("Sans18"), .bytes = @embedFile("assets/fonts/Sans18.ttf") },
        .{ .family = Font.array("SansOblique12"), .bytes = @embedFile("assets/fonts/SansOblique12.ttf") },
        .{ .family = Font.array("Serif"), .bytes = @embedFile("assets/fonts/Serif.ttf") },
        .{ .family = Font.array("SerifDisplay"), .bytes = @embedFile("assets/fonts/SerifDisplay.ttf") },
        .{ .family = Font.array("SerifItalic"), .bytes = @embedFile("assets/fonts/SerifItalic.ttf") },
    },
};

pub const without_focus_ring: dvui.Theme = blk: {
    var result = theme;
    result.focus = .transparent;
    break :blk result;
};

pub const Icon = struct {
    name: []const u8,
    tvg: []const u8,
    aspect: f32,

    pub const chevron_right: Icon = .{
        .name = "Open",
        .tvg = @embedFile("assets/icons/chevron-right.tvg"),
        .aspect = 320.0 / 512.0,
    };
    pub const circle_check: Icon = .{
        .name = "Synced",
        .tvg = @embedFile("assets/icons/circle-check.tvg"),
        .aspect = 1,
    };
    pub const circle_exclamation: Icon = .{
        .name = "Sync failed",
        .tvg = @embedFile("assets/icons/circle-exclamation.tvg"),
        .aspect = 1,
    };
    pub const cloud_arrow_down: Icon = .{
        .name = "Syncing",
        .tvg = @embedFile("assets/icons/cloud-arrow-down.tvg"),
        .aspect = 640.0 / 512.0,
    };
    pub const gear: Icon = .{
        .name = "Settings",
        .tvg = @embedFile("assets/icons/gear.tvg"),
        .aspect = 1,
    };
    pub const house: Icon = .{
        .name = "Home",
        .tvg = @embedFile("assets/icons/house.tvg"),
        .aspect = 576.0 / 512.0,
    };
    pub const minus: Icon = .{
        .name = "Spending",
        .tvg = @embedFile("assets/icons/minus.tvg"),
        .aspect = 448.0 / 512.0,
    };
    pub const money_bill: Icon = .{
        .name = "Budget",
        .tvg = @embedFile("assets/icons/money-bill.tvg"),
        .aspect = 576.0 / 512.0,
    };
    pub const plus: Icon = .{
        .name = "Income",
        .tvg = @embedFile("assets/icons/plus.tvg"),
        .aspect = 448.0 / 512.0,
    };
};
