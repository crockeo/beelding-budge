const Store = @This();

const std = @import("std");
const Io = std.Io;

const beelding = @import("beelding");
const Storage = beelding.interfaces.Storage;
const UUID = beelding.UUID;

const Balance = @import("Balance.zig");
const Date = @import("Date.zig");
const models = @import("models.zig");
const Month = @import("Month.zig");

const VERSION = 1;

pub const Error = Storage.Error || error{
    MadeByNewerVersion,
    NotFound,
};

pub const indexes = [_]Storage.Index{
    .{
        .name = "transactions_by_date",
        .version = 1,
        .kind = kind_of(models.Transaction),
        .key = transaction_key,
    },
    .{
        .name = "recurring_by_description",
        .version = 1,
        .kind = kind_of(models.Recurring),
        .key = recurring_key,
    },
    .{
        .name = "categories_by_name",
        .version = 1,
        .kind = kind_of(models.Category),
        .key = category_key,
    },
};

storage: *Storage,

pub fn default_path(arena: std.mem.Allocator, environ_map: *const std.process.Environ.Map) ![]const u8 {
    if (environ_map.get("XDG_DATA_HOME")) |data_home| {
        if (std.fs.path.isAbsolute(data_home)) {
            return try std.fs.path.join(arena, &.{ data_home, "budge", "budge.db" });
        }
    }
    const home = environ_map.get("HOME") orelse return error.HomeNotFound;
    return try std.fs.path.join(arena, &.{ home, ".local", "share", "budge", "budge.db" });
}

pub fn Record(comptime T: type) type {
    return struct {
        id: UUID,
        value: T,
    };
}

pub const Snapshot = struct {
    transactions: []const Record(models.Transaction) = &.{},
    recurring: []const Record(models.Recurring) = &.{},
    categories: []const Record(models.Category) = &.{},

    pub const Envelope = union(enum) {
        primary,
        category: Record(models.Category),
        deleted,
    };

    pub fn envelope(self: *const Snapshot, category_id: ?UUID) Envelope {
        const id = category_id orelse return .primary;
        for (self.categories) |category| {
            if (category.id.eql(id)) {
                return if (category.value.deleted) .deleted else .{ .category = category };
            }
        }
        return .primary;
    }

    pub fn find_recurring(self: *const Snapshot, id: UUID) ?Record(models.Recurring) {
        for (self.recurring) |recurring| {
            if (recurring.id.eql(id)) {
                return recurring;
            }
        }
        return null;
    }

    pub fn find_transaction(self: *const Snapshot, id: UUID) ?Record(models.Transaction) {
        for (self.transactions) |transaction| {
            if (transaction.id.eql(id)) {
                return transaction;
            }
        }
        return null;
    }

    pub fn is_in(self: *const Snapshot, category_id: ?UUID, selected: ?UUID) bool {
        return switch (self.envelope(category_id)) {
            .primary => selected == null,
            .category => |category| if (selected) |id| id.eql(category.id) else false,
            .deleted => false,
        };
    }

    pub fn balance(self: *const Snapshot, today: Date, selected: ?UUID) Balance {
        var result: Balance = .{};
        for (self.transactions) |transaction| {
            if (self.is_in(transaction.value.category_id, selected)) {
                result.add(today, transaction.value);
            }
        }
        return result;
    }
};

pub const Edit = struct {
    description: []const u8,
    cents: i64,
    category_id: ?UUID,
};

pub fn load(self: Store, arena: std.mem.Allocator, io: Io) Error!Snapshot {
    const tx = try self.storage.begin(io, .read);
    defer tx.deinit(io);
    return .{
        .transactions = try list(models.Transaction, arena, io, tx, "transactions_by_date", .descending),
        .recurring = try list(models.Recurring, arena, io, tx, "recurring_by_description", .ascending),
        .categories = try list(models.Category, arena, io, tx, "categories_by_name", .ascending),
    };
}

pub fn create_transaction(self: Store, arena: std.mem.Allocator, io: Io, transaction: models.Transaction) Error!void {
    try self.create(arena, io, transaction);
}

pub fn edit_transaction(self: Store, arena: std.mem.Allocator, io: Io, id: UUID, changes: Edit) Error!void {
    const tx = try self.storage.begin(io, .write);
    defer tx.deinit(io);
    var transaction = try find(models.Transaction, arena, io, tx, id);
    apply_edit(&transaction, changes);
    try put(arena, io, tx, id, transaction);
    try tx.commit(io);
}

pub fn delete_transaction(self: Store, arena: std.mem.Allocator, io: Io, id: UUID) Error!void {
    try self.delete(models.Transaction, arena, io, id);
}

pub fn create_recurring(self: Store, arena: std.mem.Allocator, io: Io, recurring: models.Recurring) Error!void {
    try self.create(arena, io, recurring);
}

pub fn edit_recurring(
    self: Store,
    arena: std.mem.Allocator,
    io: Io,
    id: UUID,
    changes: Edit,
    today: Date,
) Error!void {
    const tx = try self.storage.begin(io, .write);
    defer tx.deinit(io);

    var recurring = try find(models.Recurring, arena, io, tx, id);
    apply_edit(&recurring, changes);
    try put(arena, io, tx, id, recurring);

    if (try latest_occurrence(arena, io, tx, id, recurring.start_month, today.month_of())) |occurrence| {
        var transaction = occurrence.value;
        apply_edit(&transaction, changes);
        try put(arena, io, tx, occurrence.id, transaction);
    }
    try tx.commit(io);
}

pub fn delete_recurring(self: Store, arena: std.mem.Allocator, io: Io, id: UUID) Error!void {
    try self.delete(models.Recurring, arena, io, id);
}

pub fn create_category(self: Store, arena: std.mem.Allocator, io: Io, name: []const u8) Error!void {
    try self.create(arena, io, models.Category{ .name = name });
}

pub fn rename_category(self: Store, arena: std.mem.Allocator, io: Io, id: UUID, name: []const u8) Error!void {
    const tx = try self.storage.begin(io, .write);
    defer tx.deinit(io);
    var category = try find(models.Category, arena, io, tx, id);
    category.name = name;
    try put(arena, io, tx, id, category);
    try tx.commit(io);
}

pub fn delete_category(self: Store, arena: std.mem.Allocator, io: Io, id: UUID) Error!void {
    const tx = try self.storage.begin(io, .write);
    defer tx.deinit(io);
    var category = try find(models.Category, arena, io, tx, id);
    category.deleted = true;
    try put(arena, io, tx, id, category);
    try tx.commit(io);
}

pub fn fill_recurring(self: Store, arena: std.mem.Allocator, io: Io, today: Date) Error!void {
    {
        const tx = try self.storage.begin(io, .read);
        defer tx.deinit(io);
        if ((try missing_occurrences(arena, io, tx, today)).len == 0) {
            return;
        }
    }

    const tx = try self.storage.begin(io, .write);
    defer tx.deinit(io);
    try tx.set(io, try missing_occurrences(arena, io, tx, today));
    try tx.commit(io);
}

fn missing_occurrences(
    arena: std.mem.Allocator,
    io: Io,
    tx: *Storage.Transaction,
    today: Date,
) Error![]const Storage.Block {
    const categories: Snapshot = .{
        .categories = try list(models.Category, arena, io, tx, "categories_by_name", .ascending),
    };

    var missing = std.ArrayList(Storage.Block).empty;
    for (try tx.query(arena, io, .{ .index = "recurring_by_description" })) |entry| {
        const recurring = parse(models.Recurring, arena, &entry.block) orelse continue;
        if (categories.envelope(recurring.category_id) == .deleted) {
            continue;
        }

        var month = recurring.start_month;
        while (month.order(today.month_of()) != .gt) : (month = month.next()) {
            const id = occurrence_id(entry.block.id, month);
            if ((try tx.get(arena, io, &.{id})).len > 0) {
                continue;
            }
            try missing.append(arena, .{
                .id = id,
                .modified_at = generated_at(entry.block.modified_at),
                .kind = kind_of(models.Transaction),
                .version = VERSION,
                .contents = try std.json.Stringify.valueAlloc(arena, models.Transaction{
                    .description = recurring.description,
                    .cents = recurring.cents,
                    .category_id = recurring.category_id,
                    .date = month.first_day(),
                    .amortized_until = month.next().first_day(),
                    .recurring_id = entry.block.id,
                }, .{}),
            });
        }
    }
    return missing.items;
}

fn latest_occurrence(
    arena: std.mem.Allocator,
    io: Io,
    tx: *Storage.Transaction,
    recurring_id: UUID,
    start_month: Month,
    current_month: Month,
) Error!?Record(models.Transaction) {
    var latest: ?Record(models.Transaction) = null;
    var month = start_month;
    while (month.order(current_month) != .gt) : (month = month.next()) {
        const id = occurrence_id(recurring_id, month);
        const transaction = find(models.Transaction, arena, io, tx, id) catch |err| switch (err) {
            error.MadeByNewerVersion, error.NotFound => continue,
            else => return err,
        };
        latest = .{ .id = id, .value = transaction };
    }
    return latest;
}

pub fn occurrence_id(recurring_id: UUID, month: Month) UUID {
    var hash = std.crypto.hash.sha2.Sha256.init(.{});
    hash.update("budge:recurring");
    hash.update(&recurring_id.as_bytes());
    hash.update(&month.as_string());
    var bytes = hash.finalResult()[0..16].*;
    bytes[6] = (bytes[6] & 0x0f) | 0x80;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    return .from_bytes(bytes);
}

fn generated_at(recurring_modified_at: Io.Timestamp) Io.Timestamp {
    return .{ .nanoseconds = recurring_modified_at.nanoseconds - 200 * 365 * std.time.ns_per_day };
}

fn create(self: Store, arena: std.mem.Allocator, io: Io, value: anytype) Error!void {
    const tx = try self.storage.begin(io, .write);
    defer tx.deinit(io);
    try put(arena, io, tx, .v7(io), value);
    try tx.commit(io);
}

fn delete(self: Store, comptime T: type, arena: std.mem.Allocator, io: Io, id: UUID) Error!void {
    const tx = try self.storage.begin(io, .write);
    defer tx.deinit(io);
    _ = try find(T, arena, io, tx, id);
    try put(arena, io, tx, id, @as(?T, null));
    try tx.commit(io);
}

fn find(comptime T: type, arena: std.mem.Allocator, io: Io, tx: *Storage.Transaction, id: UUID) Error!T {
    const entries = try tx.get(arena, io, &.{id});
    if (entries.len == 0 or entries[0].block.contents == null) {
        return error.NotFound;
    }
    if (entries[0].block.version > VERSION) {
        return error.MadeByNewerVersion;
    }
    return parse(T, arena, &entries[0].block) orelse error.NotFound;
}

fn put(arena: std.mem.Allocator, io: Io, tx: *Storage.Transaction, id: UUID, value: anytype) Error!void {
    var modified_at = Io.Timestamp.now(io, .real);
    const existing = try tx.get(arena, io, &.{id});
    if (existing.len > 0) {
        modified_at.nanoseconds = @max(modified_at.nanoseconds, existing[0].block.modified_at.nanoseconds + 1);
    }
    try tx.set(io, &.{try to_block(arena, id, modified_at, value)});
}

pub fn to_block(arena: std.mem.Allocator, id: UUID, modified_at: Io.Timestamp, value: anytype) Error!Storage.Block {
    const T = switch (@typeInfo(@TypeOf(value))) {
        .optional => |optional| optional.child,
        else => @TypeOf(value),
    };
    return .{
        .id = id,
        .modified_at = modified_at,
        .kind = kind_of(T),
        .version = VERSION,
        .contents = if (@as(?T, value)) |v| try std.json.Stringify.valueAlloc(arena, v, .{}) else null,
    };
}

fn list(
    comptime T: type,
    arena: std.mem.Allocator,
    io: Io,
    tx: *Storage.Transaction,
    index: []const u8,
    order: Storage.Query.Order,
) Error![]const Record(T) {
    var records = std.ArrayList(Record(T)).empty;
    for (try tx.query(arena, io, .{ .index = index, .order = order })) |entry| {
        const value = parse(T, arena, &entry.block) orelse continue;
        try records.append(arena, .{ .id = entry.block.id, .value = value });
    }
    return records.items;
}

fn apply_edit(value: anytype, changes: Edit) void {
    value.description = changes.description;
    value.cents = changes.cents;
    value.category_id = changes.category_id;
}

fn transaction_key(arena: std.mem.Allocator, block: *const Storage.Block) Storage.Error!?[]const u8 {
    const transaction = parse(models.Transaction, arena, block) orelse return null;
    return try arena.dupe(u8, &transaction.date.as_string());
}

fn recurring_key(arena: std.mem.Allocator, block: *const Storage.Block) Storage.Error!?[]const u8 {
    const recurring = parse(models.Recurring, arena, block) orelse return null;
    return try std.ascii.allocLowerString(arena, recurring.description);
}

fn category_key(arena: std.mem.Allocator, block: *const Storage.Block) Storage.Error!?[]const u8 {
    const category = parse(models.Category, arena, block) orelse return null;
    return try std.ascii.allocLowerString(arena, category.name);
}

fn parse(comptime T: type, arena: std.mem.Allocator, block: *const Storage.Block) ?T {
    if (!std.mem.eql(u8, block.kind, kind_of(T))) {
        return null;
    }
    const contents = block.contents orelse return null;
    return std.json.parseFromSliceLeaky(T, arena, contents, .{ .ignore_unknown_fields = true }) catch null;
}

fn kind_of(comptime T: type) []const u8 {
    return switch (T) {
        models.Transaction => "budge:transaction",
        models.Recurring => "budge:recurring",
        models.Category => "budge:category",
        else => @compileError("No block kind for " ++ @typeName(T)),
    };
}
