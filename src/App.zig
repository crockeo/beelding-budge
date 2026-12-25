const App = @This();

const std = @import("std");
const Io = std.Io;

const beelding = @import("beelding");
const SqliteStorage = beelding.components.storage.SqliteStorage;
const dvui = @import("dvui");

const Categories = @import("screens/Categories.zig");
const Date = @import("Date.zig");
const Home = @import("screens/Home.zig");
const Recurring = @import("screens/Recurring.zig");
const Store = @import("Store.zig");
const Transactions = @import("screens/Transactions.zig");
const UUID = beelding.UUID;

gpa: std.mem.Allocator,
io: Io,
window: *dvui.Window,
sqlite: SqliteStorage,
store: Store,
watcher: Io.Future(void),
changed: std.atomic.Value(bool),
arena: std.heap.ArenaAllocator,
snapshot: Store.Snapshot,
today: Date,
screen: Screen,
home: Home,
transactions: Transactions,
recurring: Recurring,
categories: Categories,

const Screen = enum { home, transactions, recurring, categories };

pub fn init(process: std.process.Init, window: *dvui.Window) !*App {
    const self = try process.gpa.create(App);
    errdefer process.gpa.destroy(self);

    const path = try database_path(process.arena.allocator(), process.environ_map);
    try Io.Dir.cwd().createDirPath(process.io, std.fs.path.dirname(path).?);

    self.* = .{
        .gpa = process.gpa,
        .io = process.io,
        .window = window,
        .sqlite = try SqliteStorage.init(process.gpa, path, &Store.indexes),
        .store = undefined,
        .watcher = undefined,
        .changed = .init(false),
        .arena = .init(process.gpa),
        .snapshot = .{},
        .today = try Date.today(process.io),
        .screen = .home,
        .home = .{},
        .transactions = .{},
        .recurring = .{},
        .categories = .{},
    };
    errdefer self.sqlite.deinit();
    errdefer self.arena.deinit();
    self.store = .{ .storage = &self.sqlite.interface };

    try self.reload();
    self.watcher = try process.io.concurrent(watch, .{self});
    return self;
}

pub fn deinit(self: *App) void {
    self.watcher.cancel(self.io);
    self.arena.deinit();
    self.sqlite.deinit();
    self.gpa.destroy(self);
}

pub fn show(self: *App) !void {
    try self.reload_if_stale();

    var page = dvui.box(@src(), .{}, .{ .expand = .both, .background = true, .style = .window });
    defer page.deinit();

    const timer_id = page.data().id;
    if (dvui.timerDoneOrNone(timer_id)) {
        dvui.timer(timer_id, 60 * std.time.us_per_s);
    }

    self.show_navigation();
    switch (self.screen) {
        inline else => |screen| @field(self, @tagName(screen)).show(self),
    }
}

pub fn category_name(self: *const App, id: ?UUID) []const u8 {
    return switch (self.snapshot.envelope(id)) {
        .category => |category| category.value.name,
        else => "Primary",
    };
}

pub fn succeeded(_: *App, result: Store.Error!void) bool {
    result catch |err| {
        std.log.err("Failed to save: {}", .{err});
        dvui.toast(@src(), .{ .message = switch (err) {
            error.MadeByNewerVersion => "Update Budge on this computer to edit this.",
            error.NotFound => "This has been deleted.",
            else => "Couldn't save. Please try again.",
        } });
        return false;
    };
    return true;
}

fn show_navigation(self: *App) void {
    var row = dvui.box(@src(), .{ .dir = .horizontal, .equal_space = true }, .{ .expand = .horizontal });
    defer row.deinit();

    inline for (.{
        .{ Screen.home, "Home" },
        .{ Screen.transactions, "Transactions" },
        .{ Screen.recurring, "Recurring" },
        .{ Screen.categories, "Categories" },
    }, 0..) |item, i| {
        const screen, const label = item;
        if (dvui.button(@src(), label, .{}, .{
            .id_extra = i,
            .expand = .horizontal,
            .style = if (self.screen == screen) .highlight else .control,
        })) {
            self.open(screen);
        }
    }
}

fn open(self: *App, screen: Screen) void {
    self.screen = screen;
    switch (screen) {
        .home => self.home.form.wants_focus = true,
        inline else => |other| @field(self, @tagName(other)) = .{},
    }
}

fn reload_if_stale(self: *App) !void {
    const today = try Date.today(self.io);
    if (!self.changed.swap(false, .acquire) and today.eql(self.today)) {
        return;
    }
    self.today = today;
    self.reload() catch |err| {
        std.log.err("Failed to load: {}", .{err});
        dvui.toast(@src(), .{ .message = "Couldn't load your budget." });
    };
}

fn reload(self: *App) Store.Error!void {
    var arena = std.heap.ArenaAllocator.init(self.gpa);
    errdefer arena.deinit();

    try self.store.fill_recurring(arena.allocator(), self.io, self.today);
    const snapshot = try self.store.load(arena.allocator(), self.io);

    self.arena.deinit();
    self.arena = arena;
    self.snapshot = snapshot;
}

fn watch(self: *App) void {
    var sequence: u64 = 0;
    while (true) {
        sequence = self.store.storage.wait(self.io, sequence) catch |err| {
            if (err != error.Canceled) {
                std.log.err("Failed to wait for changes: {}", .{err});
            }
            return;
        };
        self.changed.store(true, .release);
        dvui.refresh(self.window, @src(), null);
    }
}

fn database_path(arena: std.mem.Allocator, environ_map: *const std.process.Environ.Map) ![]const u8 {
    if (environ_map.get("XDG_DATA_HOME")) |data_home| {
        if (std.fs.path.isAbsolute(data_home)) {
            return try std.fs.path.join(arena, &.{ data_home, "budge", "budge.db" });
        }
    }
    const home = environ_map.get("HOME") orelse return error.HomeNotFound;
    return try std.fs.path.join(arena, &.{ home, ".local", "share", "budge", "budge.db" });
}
