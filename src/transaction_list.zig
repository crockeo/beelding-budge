const std = @import("std");

const dvui = @import("dvui");
const UUID = @import("beelding").UUID;

const App = @import("App.zig");
const Date = @import("Date.zig");
const models = @import("models.zig");
const Store = @import("Store.zig");
const widgets = @import("widgets.zig");

pub const Filter = union(enum) {
    primary,
    category: UUID,
    recurring: UUID,

    fn matches(self: Filter, snapshot: *const Store.Snapshot, transaction: models.Transaction) bool {
        return switch (self) {
            .primary => {
                if (transaction.recurring_id) |id| {
                    if (snapshot.find_recurring(id) != null) {
                        return false;
                    }
                }
                return snapshot.is_in(transaction.category_id, null);
            },
            .category => |id| snapshot.is_in(transaction.category_id, id),
            .recurring => |id| if (transaction.recurring_id) |recurring_id| recurring_id.eql(id) else false,
        };
    }
};

pub fn show(app: *App, scroll: *const dvui.ScrollInfo, filter: Filter) void {
    const row_gap: f32 = if (filter == .primary) 8 else 0;
    var column = dvui.box(@src(), .{}, .{ .expand = .horizontal });
    defer column.deinit();

    const top = scroll.viewport.y - column.data().rect.y - 200;
    const bottom = top + @max(scroll.viewport.h, dvui.windowRect().h) + 400;

    var height: f32 = 28 + row_gap;
    var skipped_above: f32 = 0;
    var skipped_below: f32 = 0;
    for (app.snapshot.transactions, 0..) |transaction, i| {
        if (!filter.matches(&app.snapshot, transaction.value)) {
            continue;
        }
        if (height == 28 + row_gap) {
            widgets.heading(@src(), "Transactions");
        }

        const detail_count: usize = if (transaction.value.amortized_until == null) 1 else 2;
        const row_height = widgets.chip_height(detail_count) + row_gap;
        defer height += row_height;
        if (height + row_height < top) {
            skipped_above += row_height;
            continue;
        }
        if (height > bottom) {
            skipped_below += row_height;
            continue;
        }
        if (skipped_above > 0) {
            widgets.gap(@src(), skipped_above);
            skipped_above = 0;
        }
        _ = dvui.spacer(@src(), .{ .id_extra = i, .min_size_content = .height(row_gap) });
        show_transaction(app, i, transaction);
    }
    if (skipped_above + skipped_below > 0) {
        widgets.gap(@src(), skipped_above + skipped_below);
    }
    if (filter == .primary and height == 28 + row_gap) {
        widgets.heading(@src(), "Transactions");
    }
}

fn show_transaction(app: *App, index: usize, transaction: Store.Record(models.Transaction)) void {
    const arena = dvui.currentWindow().arena();
    const value = transaction.value;
    const details = [_][]const u8{
        occurred_at(arena, transaction) catch "",
        if (value.amortized_until) |date|
            std.fmt.allocPrint(arena, "Amortized until: {s}", .{date.as_string()}) catch ""
        else
            "",
    };
    if (widgets.chip(@src(), index, .{
        .title = value.description,
        .details = if (value.amortized_until == null) details[0..1] else &details,
        .cents = value.cents,
    })) {
        app.open(.{ .transaction = .init(transaction) });
    }
}

fn occurred_at(
    arena: std.mem.Allocator,
    transaction: Store.Record(models.Transaction),
) error{OutOfMemory}![]const u8 {
    const date = transaction.value.date;
    const day = try std.fmt.allocPrint(arena, "{s} {d}, {d}", .{ date.month_of().name()[0..3], date.day, date.year });
    if (transaction.value.recurring_id != null) {
        return day;
    }

    const bytes = transaction.id.as_bytes();
    const created_at = Date.Time.at(std.mem.readInt(u48, bytes[0..6], .big) / 1000) catch return day;
    if (bytes[6] >> 4 != 7 or !created_at.date.eql(date)) {
        return day;
    }
    return try std.fmt.allocPrint(arena, "{s}, {d:0>2}:{d:0>2} {s}", .{
        day,
        (@as(u8, created_at.hour) + 11) % 12 + 1,
        created_at.minute,
        if (created_at.hour < 12) "AM" else "PM",
    });
}
