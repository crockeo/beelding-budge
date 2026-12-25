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

pub fn parse(string: []const u8) ?i64 {
    var cents: i64 = 0;
    var digits: usize = 0;
    var decimals: ?usize = null;
    for (std.mem.trimStart(u8, std.mem.trim(u8, string, " "), "$")) |byte| {
        switch (byte) {
            '0'...'9' => {
                if (decimals) |count| {
                    if (count == 2) {
                        return null;
                    }
                    decimals = count + 1;
                }
                digits += 1;
                if (digits > 14) {
                    return null;
                }
                cents = cents * 10 + (byte - '0');
            },
            ',' => if (decimals != null) return null,
            '.' => {
                if (decimals != null) {
                    return null;
                }
                decimals = 0;
            },
            else => return null,
        }
    }
    if (digits == 0) {
        return null;
    }
    return switch (decimals orelse 0) {
        0 => cents * 100,
        1 => cents * 10,
        else => cents,
    };
}
