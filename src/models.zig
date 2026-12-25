const UUID = @import("beelding").UUID;

const Date = @import("Date.zig");
const Month = @import("Month.zig");

pub const Transaction = struct {
    description: []const u8,
    cents: i64,
    category_id: ?UUID = null,
    date: Date,
    amortized_until: ?Date = null,
    recurring_id: ?UUID = null,
};

pub const Recurring = struct {
    description: []const u8,
    cents: i64,
    category_id: ?UUID = null,
    start_month: Month,
};

pub const Category = struct {
    name: []const u8,
    deleted: bool = false,
};
