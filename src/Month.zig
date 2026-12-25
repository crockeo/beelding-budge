const Month = @This();

const std = @import("std");

const Date = @import("Date.zig");

year: u16,
month: u4,

pub fn parse(string: []const u8) error{InvalidMonth}!Month {
    if (string.len != 7 or string[4] != '-') {
        return error.InvalidMonth;
    }
    for (string, 0..) |byte, i| {
        if (i != 4 and !std.ascii.isDigit(byte)) {
            return error.InvalidMonth;
        }
    }
    const year = std.fmt.parseInt(u16, string[0..4], 10) catch return error.InvalidMonth;
    const month = std.fmt.parseInt(u4, string[5..], 10) catch return error.InvalidMonth;
    if (year < 1 or month < 1 or month > 12) {
        return error.InvalidMonth;
    }
    return .{ .year = year, .month = month };
}

pub fn as_string(self: Month) [7]u8 {
    var buf: [7]u8 = undefined;
    _ = std.fmt.bufPrint(&buf, "{d:0>4}-{d:0>2}", .{ self.year, self.month }) catch unreachable;
    return buf;
}

pub fn first_day(self: Month) Date {
    return .{ .year = self.year, .month = self.month, .day = 1 };
}

pub fn name(self: Month) []const u8 {
    return switch (self.month) {
        1 => "January",
        2 => "February",
        3 => "March",
        4 => "April",
        5 => "May",
        6 => "June",
        7 => "July",
        8 => "August",
        9 => "September",
        10 => "October",
        11 => "November",
        12 => "December",
        else => unreachable,
    };
}

pub fn previous(self: Month) Month {
    if (self.month == 1) {
        return .{ .year = self.year - 1, .month = 12 };
    }
    return .{ .year = self.year, .month = self.month - 1 };
}

pub fn next(self: Month) Month {
    if (self.month == 12) {
        return .{ .year = self.year + 1, .month = 1 };
    }
    return .{ .year = self.year, .month = self.month + 1 };
}

pub fn order(self: Month, other: Month) std.math.Order {
    if (self.year != other.year) {
        return std.math.order(self.year, other.year);
    }
    return std.math.order(self.month, other.month);
}

pub fn jsonStringify(self: Month, jws: anytype) error{WriteFailed}!void {
    try jws.write(&self.as_string());
}

pub fn jsonParse(allocator: std.mem.Allocator, source: anytype, options: std.json.ParseOptions) !Month {
    const string = try std.json.innerParse([]const u8, allocator, source, options);
    return parse(string) catch error.InvalidCharacter;
}
