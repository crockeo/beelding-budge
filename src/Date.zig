const Date = @This();

const std = @import("std");
const Io = std.Io;
const epoch = std.time.epoch;

const Month = @import("Month.zig");

year: u16,
month: u4,
day: u5,

pub const Time = struct {
    date: Date,
    hour: u5,
    minute: u6,

    pub fn at(seconds: i64) error{LocalTimeFailed}!Time {
        const time: std.c.time_t = @intCast(seconds);
        var local: LocalTime = undefined;
        if (localtime_r(&time, &local) == null) {
            return error.LocalTimeFailed;
        }
        return .{
            .date = .{
                .year = @intCast(local.year + 1900),
                .month = @intCast(local.month + 1),
                .day = @intCast(local.day),
            },
            .hour = @intCast(local.hour),
            .minute = @intCast(local.minute),
        };
    }
};

pub fn today(io: Io) error{LocalTimeFailed}!Date {
    return (try Time.at(Io.Timestamp.now(io, .real).toSeconds())).date;
}

pub fn parse(string: []const u8) error{InvalidDate}!Date {
    if (string.len != 10 or string[7] != '-') {
        return error.InvalidDate;
    }
    const month = Month.parse(string[0..7]) catch return error.InvalidDate;
    for (string[8..]) |byte| {
        if (!std.ascii.isDigit(byte)) {
            return error.InvalidDate;
        }
    }
    const day = std.fmt.parseInt(u5, string[8..], 10) catch return error.InvalidDate;
    if (day < 1 or day > epoch.getDaysInMonth(month.year, @fromBackingInt(month.month))) {
        return error.InvalidDate;
    }
    return .{ .year = month.year, .month = month.month, .day = day };
}

pub fn as_string(self: Date) [10]u8 {
    var buf: [10]u8 = undefined;
    _ = std.fmt.bufPrint(&buf, "{d:0>4}-{d:0>2}-{d:0>2}", .{ self.year, self.month, self.day }) catch unreachable;
    return buf;
}

pub fn month_of(self: Date) Month {
    return .{ .year = self.year, .month = self.month };
}

pub fn eql(self: Date, other: Date) bool {
    return self.days_since(other) == 0;
}

pub fn days_since(self: Date, earlier: Date) i32 {
    return self.day_number() - earlier.day_number();
}

fn day_number(self: Date) i32 {
    const years = @as(i32, self.year) - 1;
    var days = years * 365 + @divFloor(years, 4) - @divFloor(years, 100) + @divFloor(years, 400);
    for (1..self.month) |month| {
        days += epoch.getDaysInMonth(self.year, @fromBackingInt(@intCast(month)));
    }
    return days + self.day;
}

pub fn jsonStringify(self: Date, jws: anytype) error{WriteFailed}!void {
    try jws.write(&self.as_string());
}

pub fn jsonParse(allocator: std.mem.Allocator, source: anytype, options: std.json.ParseOptions) !Date {
    const string = try std.json.innerParse([]const u8, allocator, source, options);
    return parse(string) catch error.InvalidCharacter;
}

const LocalTime = extern struct {
    second: c_int,
    minute: c_int,
    hour: c_int,
    day: c_int,
    month: c_int,
    year: c_int,
    week_day: c_int,
    year_day: c_int,
    is_daylight_saving: c_int,
    utc_offset: c_long,
    zone: ?[*:0]const u8,
};

extern "c" fn localtime_r(seconds: *const std.c.time_t, result: *LocalTime) ?*LocalTime;
