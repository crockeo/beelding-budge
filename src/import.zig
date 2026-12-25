const std = @import("std");
const Io = std.Io;

const beelding = @import("beelding");
const SqliteStorage = beelding.components.storage.SqliteStorage;
const Storage = beelding.interfaces.Storage;
const UUID = beelding.UUID;

const Date = @import("Date.zig");
const models = @import("models.zig");
const money = @import("money.zig");
const Month = @import("Month.zig");
const Store = @import("Store.zig");

const Export = struct {
    categories: []const Category,
    recurring_transactions: []const Recurring,
    totals: []const Total,
    transactions: []const Transaction,

    const Category = struct {
        id: UUID,
        name: []const u8,
        deleted: bool,
        modified_at: i64,
    };

    const Recurring = struct {
        id: UUID,
        description: []const u8,
        cents: i64,
        currency: []const u8,
        category_id: ?UUID,
        next_date: Date,
        recurrence_rule: []const u8,
        is_monthly: bool,
        deleted: bool,
        created_at: i64,
        modified_at: i64,
    };

    const Total = struct {
        category_id: ?UUID,
        cents: i64,
        count: usize,
    };

    const Transaction = struct {
        id: UUID,
        description: []const u8,
        cents: i64,
        currency: []const u8,
        category_id: ?UUID,
        occurred_at: i64,
        utc_date: Date,
        amortized_until: ?Date,
        recurring_id: ?UUID,
        deleted: bool,
        modified_at: i64,
    };
};

const Item = struct {
    label: []const u8,
    block: Storage.Block,
};

const Comparison = struct {
    missing: usize = 0,
    older_here: usize = 0,
    newer_here: usize = 0,

    fn is_match(self: Comparison) bool {
        return self.missing + self.older_here + self.newer_here == 0;
    }
};

pub fn main(init: std.process.Init) !u8 {
    const arena = init.arena.allocator();

    var buffer: [4096]u8 = undefined;
    var stdout = Io.File.stdout().writer(init.io, &buffer);
    const out = &stdout.interface;
    defer out.flush() catch {};

    const args = try init.minimal.args.toSlice(arena);
    const check_only = args.len == 3 and std.mem.eql(u8, args[1], "--check");
    if (args.len != 2 and !check_only) {
        try out.writeAll("Usage: budge-import [--check] <export.json>\n");
        return 2;
    }

    const contents = try Io.Dir.cwd().readFileAlloc(init.io, args[args.len - 1], arena, .unlimited);
    const data = try std.json.parseFromSliceLeaky(Export, arena, contents, .{});
    if (!try is_supported(out, data)) {
        return 1;
    }
    const items = try translate(arena, data);

    const path = try Store.default_path(arena, init.environ_map);
    if (check_only) {
        Io.Dir.cwd().access(init.io, path, .{}) catch |err| {
            try out.print("Can't open {s}: {t}\n", .{ path, err });
            return 1;
        };
    } else {
        try Io.Dir.cwd().createDirPath(init.io, std.fs.path.dirname(path).?);
    }
    var sqlite = try SqliteStorage.init(init.gpa, path, &Store.indexes);
    defer sqlite.deinit();
    const store: Store = .{ .storage = &sqlite.interface };

    if (!check_only) {
        try out.print("Saved {d} new or updated records to {s}.\n\n", .{ try save(arena, init.io, store, items), path });
    }

    const comparison = try compare(arena, init.io, out, store, items);
    const totals_match = try compare_totals(arena, init.io, out, store, data, items);
    if (!comparison.is_match() or !totals_match) {
        try out.writeAll("\nBudge and this computer don't match.\n");
        return 1;
    }
    try out.print("\nAll {d} records match.\n", .{items.len});
    return 0;
}

fn is_supported(out: *Io.Writer, data: Export) !bool {
    var supported = true;
    for (data.recurring_transactions) |recurring| {
        if (!recurring.deleted and !recurring.is_monthly) {
            supported = false;
            try out.print("\"{s}\" repeats in a way this app doesn't support: {s}\n", .{
                recurring.description,
                recurring.recurrence_rule,
            });
        }
    }

    var currency: ?[]const u8 = null;
    for (data.transactions) |transaction| {
        if (transaction.deleted) {
            continue;
        }
        const expected = currency orelse transaction.currency;
        currency = expected;
        if (!std.mem.eql(u8, expected, transaction.currency)) {
            supported = false;
            try out.print("\"{s}\" is in {s}, but others are in {s}.\n", .{
                transaction.description,
                transaction.currency,
                expected,
            });
        }
    }
    for (data.recurring_transactions) |recurring| {
        const expected = currency orelse recurring.currency;
        if (!recurring.deleted and !std.mem.eql(u8, expected, recurring.currency)) {
            supported = false;
            try out.print("\"{s}\" is in {s}, but others are in {s}.\n", .{
                recurring.description,
                recurring.currency,
                expected,
            });
        }
    }

    if (!supported) {
        try out.writeAll("\nNothing was imported.\n");
    }
    return supported;
}

fn translate(arena: std.mem.Allocator, data: Export) ![]const Item {
    var items = std.ArrayList(Item).empty;
    for (data.categories) |category| {
        try items.append(arena, .{
            .label = category.name,
            .block = try Store.to_block(arena, category.id, from_micros(category.modified_at), models.Category{
                .name = category.name,
                .deleted = category.deleted,
            }),
        });
    }

    var occurrences = std.AutoHashMapUnmanaged(UUID, *const Export.Transaction).empty;
    for (data.transactions) |*transaction| {
        const recurring_id = transaction.recurring_id orelse continue;
        const entry = try occurrences.getOrPut(arena, Store.occurrence_id(recurring_id, transaction.utc_date.month_of()));
        if (!entry.found_existing or transaction.id.value < entry.value_ptr.*.id.value) {
            entry.value_ptr.* = transaction;
        }
    }

    for (data.transactions) |*transaction| {
        var id = transaction.id;
        var date = (try Date.Time.at(@divFloor(transaction.occurred_at, std.time.us_per_s))).date;
        if (transaction.recurring_id) |recurring_id| {
            date = transaction.utc_date;
            const occurrence_id = Store.occurrence_id(recurring_id, date.month_of());
            if (occurrences.get(occurrence_id).? == transaction) {
                id = occurrence_id;
            }
        }
        try items.append(arena, .{
            .label = transaction.description,
            .block = try Store.to_block(
                arena,
                id,
                from_micros(transaction.modified_at),
                if (transaction.deleted) null else @as(?models.Transaction, .{
                    .description = transaction.description,
                    .cents = transaction.cents,
                    .category_id = transaction.category_id,
                    .date = date,
                    .amortized_until = transaction.amortized_until,
                    .recurring_id = transaction.recurring_id,
                }),
            ),
        });
    }

    for (data.recurring_transactions) |recurring| {
        var start_month = recurring.next_date.month_of();
        for (data.transactions) |transaction| {
            const recurring_id = transaction.recurring_id orelse continue;
            if (recurring_id.eql(recurring.id) and transaction.utc_date.month_of().order(start_month) == .lt) {
                start_month = transaction.utc_date.month_of();
            }
        }
        try items.append(arena, .{
            .label = recurring.description,
            .block = try Store.to_block(
                arena,
                recurring.id,
                from_micros(recurring.modified_at),
                if (recurring.deleted) null else @as(?models.Recurring, .{
                    .description = recurring.description,
                    .cents = recurring.cents,
                    .category_id = recurring.category_id,
                    .start_month = start_month,
                }),
            ),
        });

        var month = start_month;
        while (month.order(recurring.next_date.month_of()) == .lt) : (month = month.next()) {
            const id = Store.occurrence_id(recurring.id, month);
            if (!occurrences.contains(id)) {
                try items.append(arena, .{
                    .label = recurring.description,
                    .block = try Store.to_block(
                        arena,
                        id,
                        from_micros(recurring.created_at),
                        @as(?models.Transaction, null),
                    ),
                });
            }
        }
    }
    return items.items;
}

fn save(arena: std.mem.Allocator, io: Io, store: Store, items: []const Item) !usize {
    const tx = try store.storage.begin(io, .write);
    defer tx.deinit(io);

    var count: usize = 0;
    for (items) |item| {
        const existing = try tx.get(arena, io, &.{item.block.id});
        if (existing.len > 0 and !item.block.supersedes(&existing[0].block)) {
            continue;
        }
        try tx.set(io, &.{item.block});
        count += 1;
    }
    try tx.commit(io);
    return count;
}

fn compare(arena: std.mem.Allocator, io: Io, out: *Io.Writer, store: Store, items: []const Item) !Comparison {
    const tx = try store.storage.begin(io, .read);
    defer tx.deinit(io);

    var comparison: Comparison = .{};
    for (items) |item| {
        const existing = try tx.get(arena, io, &.{item.block.id});
        if (existing.len == 0) {
            comparison.missing += 1;
            try out.print("Missing here: \"{s}\"\n", .{item.label});
            continue;
        }
        const block = &existing[0].block;
        if (is_same(block.contents, item.block.contents)) {
            continue;
        }
        if (block.supersedes(&item.block)) {
            comparison.newer_here += 1;
            try out.print("Changed here since: \"{s}\"\n", .{item.label});
        } else {
            comparison.older_here += 1;
            try out.print("Changed in budge since: \"{s}\"\n", .{item.label});
        }
    }
    return comparison;
}

fn compare_totals(
    arena: std.mem.Allocator,
    io: Io,
    out: *Io.Writer,
    store: Store,
    data: Export,
    items: []const Item,
) !bool {
    var imported = std.AutoHashMapUnmanaged(UUID, void).empty;
    for (items) |item| {
        try imported.put(arena, item.block.id, {});
    }

    var totals = std.AutoHashMapUnmanaged(?UUID, Export.Total).empty;
    var only_here: usize = 0;
    const snapshot = try store.load(arena, io);
    for (snapshot.transactions) |transaction| {
        if (!imported.contains(transaction.id)) {
            only_here += 1;
            continue;
        }
        const entry = try totals.getOrPutValue(arena, transaction.value.category_id, .{
            .category_id = transaction.value.category_id,
            .cents = 0,
            .count = 0,
        });
        entry.value_ptr.cents += transaction.value.cents;
        entry.value_ptr.count += 1;
    }

    var is_match = true;
    try out.writeAll("Category totals, in budge and here:\n");
    for (data.totals) |expected| {
        const actual: Export.Total = if (totals.fetchRemove(expected.category_id)) |entry| entry.value else .{
            .category_id = expected.category_id,
            .cents = 0,
            .count = 0,
        };
        const matches = actual.cents == expected.cents and actual.count == expected.count;
        is_match = is_match and matches;
        try out.print("  {s} {s}: {s} from {d}, {s} from {d}\n", .{
            if (matches) "ok" else "DIFFERENT",
            category_name(data, expected.category_id),
            try money.format(arena, -expected.cents),
            expected.count,
            try money.format(arena, -actual.cents),
            actual.count,
        });
    }
    if (totals.count() > 0) {
        is_match = false;
        try out.print("  DIFFERENT {d} categories have transactions only here\n", .{totals.count()});
    }
    if (only_here > 0) {
        try out.print("{d} transactions are only on this computer.\n", .{only_here});
    }
    return is_match;
}

fn category_name(data: Export, id: ?UUID) []const u8 {
    const category_id = id orelse return "Primary";
    for (data.categories) |category| {
        if (category.id.eql(category_id)) {
            return category.name;
        }
    }
    return "Unknown";
}

fn is_same(a: ?[]const u8, b: ?[]const u8) bool {
    if (a == null or b == null) {
        return a == null and b == null;
    }
    return std.mem.eql(u8, a.?, b.?);
}

fn from_micros(micros: i64) Io.Timestamp {
    return .{ .nanoseconds = @as(i96, micros) * std.time.ns_per_us };
}
