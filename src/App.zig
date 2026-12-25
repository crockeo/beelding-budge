const App = @This();

const std = @import("std");
const Io = std.Io;

const beelding = @import("beelding");
const SqliteStorage = beelding.components.storage.SqliteStorage;
const dvui = @import("dvui");

const Date = @import("Date.zig");
const Store = @import("Store.zig");
const Syncer = @import("Syncer.zig");
const theme = @import("theme.zig");
const widgets = @import("widgets.zig");

gpa: std.mem.Allocator,
io: Io,
window: *dvui.Window,
sqlite: SqliteStorage,
store: Store,
syncer: Syncer,
watcher: Io.Future(void),
changed: std.atomic.Value(bool),
arena: std.heap.ArenaAllocator,
snapshot: Store.Snapshot,
today: Date,
path: []const u8,
history: std.ArrayList(Entry),
next_entry_id: usize,
navigation: ?Navigation,

pub const Page = union(enum) {
    home: @import("screens/Home.zig"),
    settings: @import("screens/Settings.zig"),
    budget: @import("screens/Budget.zig"),
    categories: @import("screens/Categories.zig"),
    category: @import("screens/Category.zig"),
    recurring_transactions: @import("screens/RecurringTransactions.zig"),
    recurring_transaction: @import("screens/RecurringTransaction.zig"),
    transactions: @import("screens/Transactions.zig"),
    transaction: @import("screens/Transaction.zig"),
};

const Entry = struct {
    id: usize,
    page: Page,
};

const Navigation = union(enum) {
    open: Page,
    open_tab: Page,
    back,
};

pub fn init(process: std.process.Init, window: *dvui.Window) !*App {
    const self = try process.gpa.create(App);
    errdefer process.gpa.destroy(self);

    const path = try Store.default_path(process.arena.allocator(), process.environ_map);
    try Io.Dir.cwd().createDirPath(process.io, std.fs.path.dirname(path).?);

    self.* = .{
        .gpa = process.gpa,
        .io = process.io,
        .window = window,
        .sqlite = try SqliteStorage.init(process.gpa, path, &Store.indexes),
        .store = undefined,
        .syncer = undefined,
        .watcher = undefined,
        .changed = .init(false),
        .arena = .init(process.gpa),
        .snapshot = .{},
        .today = try Date.today(process.io),
        .path = path,
        .history = .empty,
        .next_entry_id = 0,
        .navigation = null,
    };
    errdefer self.sqlite.deinit();
    errdefer self.arena.deinit();
    errdefer self.history.deinit(self.gpa);
    self.store = .{ .storage = &self.sqlite.interface };

    window.themeSet(theme.theme);
    try self.push(.{ .home = .{} });
    try self.reload();
    try self.syncer.init(process, window, self.store.storage, std.fs.path.dirname(path).?);
    errdefer self.syncer.deinit();
    self.watcher = try process.io.concurrent(watch, .{self});
    return self;
}

pub fn deinit(self: *App) void {
    self.watcher.cancel(self.io);
    self.syncer.deinit();
    self.history.deinit(self.gpa);
    self.arena.deinit();
    self.sqlite.deinit();
    self.gpa.destroy(self);
}

pub fn show(self: *App) !void {
    try self.reload_if_stale();

    update_focus_ring();

    {
        var window = dvui.box(@src(), .{}, .{ .expand = .both, .background = true, .style = .window });
        defer window.deinit();

        const timer_id = window.data().id;
        if (dvui.timerDoneOrNone(timer_id)) {
            dvui.timer(timer_id, 60 * std.time.us_per_s);
        }

        const width = dvui.windowRect().w;
        const left = @max(0, @floor((width - 640) / 2)) + 16;
        const right = @max(16, width - left - 608);
        var column = dvui.box(@src(), .{}, .{ .expand = .both, .padding = .{ .x = left, .y = 16, .w = right, .h = 16 } });
        defer column.deinit();

        self.show_header();
        const entry = &self.history.items[self.history.items.len - 1];
        {
            var content = dvui.box(@src(), .{}, .{
                .id_extra = entry.id,
                .expand = .both,
                .margin = .{ .y = 16, .h = 16 },
                .max_size_content = .height(0),
            });
            defer content.deinit();
            switch (entry.page) {
                inline else => |*page| page.show(self),
            }
        }
        self.show_navigation();
    }

    self.handle_back_events();
    try self.navigate();
}

pub fn open(self: *App, page: Page) void {
    self.navigation = .{ .open = page };
}

pub fn back(self: *App) void {
    self.navigation = .back;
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

fn show_header(self: *App) void {
    var row = dvui.box(@src(), .{ .dir = .horizontal }, .{ .expand = .horizontal, .min_size_content = .height(20) });
    defer row.deinit();
    self.show_sync_status();
    if (self.history.items.len == 1) {
        return;
    }

    var button: dvui.ButtonWidget = undefined;
    button.init(@src(), .{ .draw_focus = widgets.shows_focus }, .{ .margin = .{}, .padding = .{}, .background = false });
    defer button.deinit();
    button.processEvents();
    widgets.text(@src(), "Back", theme.small, .{ .color_text = widgets.faded(if (button.hover) 0.5 else 0.3) });
    button.drawFocus();
    if (button.clicked()) {
        self.back();
    }
}

fn show_sync_status(self: *App) void {
    const status = self.syncer.status() orelse return;
    var row = dvui.box(@src(), .{ .dir = .horizontal }, .{ .gravity_x = 1 });
    defer row.deinit();
    widgets.text(@src(), switch (status) {
        .offline => "Offline",
        .syncing => "Syncing...",
        .synced => "Synced!",
        .failed => "Sync failed!",
    }, theme.small, .{ .color_text = widgets.faded(0.3) });
    const which: theme.Icon = switch (status) {
        .offline => return,
        .syncing => .cloud_arrow_down,
        .synced => .circle_check,
        .failed => .circle_exclamation,
    };
    widgets.icon(@src(), which, 14, .{ .gravity_y = 0.5, .margin = .{ .x = 4 }, .color_text = widgets.faded(0.3) });
}

fn show_navigation(self: *App) void {
    widgets.divider(@src(), .{ .margin = .{ .h = 16 } });
    var row = dvui.box(@src(), .{ .dir = .horizontal, .equal_space = true }, .{ .expand = .horizontal });
    defer row.deinit();

    if (widgets.nav_button(@src(), .house, "Home")) {
        self.navigation = .{ .open_tab = .{ .home = .{} } };
    }
    if (widgets.nav_button(@src(), .gear, "Settings")) {
        self.navigation = .{ .open_tab = .{ .settings = .{} } };
    }
    const month = std.fmt.allocPrint(dvui.currentWindow().arena(), "{s} {d}", .{
        self.today.month_of().name()[0..3],
        self.today.year,
    }) catch "Budget";
    if (widgets.nav_button(@src(), .money_bill, month)) {
        self.navigation = .{ .open_tab = .{ .budget = .{} } };
    }
}

fn update_focus_ring() void {
    for (dvui.events()) |*event| {
        switch (event.evt) {
            .key => |key| if (key.code == .tab) {
                widgets.shows_focus = true;
            },
            .mouse => |mouse| if (mouse.action == .press) {
                widgets.shows_focus = false;
            },
            else => {},
        }
    }
}

fn handle_back_events(self: *App) void {
    for (dvui.events()) |*event| {
        if (event.handled) {
            continue;
        }
        const is_back = switch (event.evt) {
            .key => |key| key.code == .escape and key.action == .down,
            .mouse => |mouse| mouse.button == .four and mouse.action == .press,
            else => false,
        };
        if (is_back) {
            self.back();
        }
    }
}

fn navigate(self: *App) error{OutOfMemory}!void {
    const navigation = self.navigation orelse return;
    self.navigation = null;
    switch (navigation) {
        .open => |page| try self.push(page),
        .open_tab => |page| {
            self.history.shrinkRetainingCapacity(1);
            if (page != .home) {
                try self.push(page);
            }
        },
        .back => if (self.history.items.len > 1) {
            _ = self.history.pop();
        },
    }
    dvui.focusWidget(null, null, null);
    dvui.refresh(null, @src(), null);
}

fn push(self: *App, page: Page) error{OutOfMemory}!void {
    try self.history.append(self.gpa, .{ .id = self.next_entry_id, .page = page });
    self.next_entry_id += 1;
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
        self.syncer.note_change();
        self.changed.store(true, .release);
        dvui.refresh(self.window, @src(), null);
    }
}
