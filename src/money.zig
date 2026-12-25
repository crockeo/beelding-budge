const std = @import("std");

pub fn format(arena: std.mem.Allocator, cents: i64) error{OutOfMemory}![]const u8 {
    const magnitude = @abs(cents);
    const dollars = try std.fmt.allocPrint(arena, "{d}", .{magnitude / 100});

    var result = std.ArrayList(u8).empty;
    if (cents < 0) {
        try result.append(arena, '-');
    }
    try result.append(arena, '$');
    for (dollars, 0..) |digit, i| {
        if (i > 0 and (dollars.len - i) % 3 == 0) {
            try result.append(arena, ',');
        }
        try result.append(arena, digit);
    }
    try result.print(arena, ".{d:0>2}", .{magnitude % 100});
    return result.items;
}

pub fn format_accounting(arena: std.mem.Allocator, cents: i64) error{OutOfMemory}![]const u8 {
    if (cents >= 0) {
        return try format(arena, cents);
    }
    return try std.fmt.allocPrint(arena, "({s})", .{try format(arena, -cents)});
}

pub fn parse_digits(string: []const u8) i64 {
    var cents: i64 = 0;
    for (string) |byte| {
        if (std.ascii.isDigit(byte) and cents < 10_000_000_000_000) {
            cents = cents * 10 + (byte - '0');
        }
    }
    return cents;
}
