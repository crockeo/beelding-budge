const Syncer = @This();

const std = @import("std");
const Io = std.Io;

const beelding = @import("beelding");
const Profile = beelding.Profile;
const Storage = beelding.interfaces.Storage;
const Sync = beelding.Sync;
const UnixTransport = beelding.components.transport.UnixTransport;
const dvui = @import("dvui");

arena: std.heap.ArenaAllocator,
gpa: std.mem.Allocator,
io: Io,
window: *dvui.Window,
storage: *Storage,
config_path: []const u8,
config: ?Config,
config_problem: ?[]const u8,
state: std.atomic.Value(State),
changed_at: std.atomic.Value(i64),
synced_at: std.atomic.Value(i64),
transport: UnixTransport,
task: ?Io.Future(void),

pub const Config = struct {
    private_key_path: []const u8,
    uds_path: []const u8,
};

pub const Status = enum {
    offline,
    syncing,
    synced,
    failed,
};

const State = enum(u8) {
    connecting,
    synced,
    failed,
    key_denied,
    key_missing,
    not_running,
    socket_denied,
    untrusted,
};

pub fn init(self: *Syncer, process: std.process.Init, window: *dvui.Window, storage: *Storage) !void {
    self.* = .{
        .arena = .init(process.gpa),
        .gpa = process.gpa,
        .io = process.io,
        .window = window,
        .storage = storage,
        .config_path = process.environ_map.get("BUDGE_CONFIG_PATH") orelse "/etc/budge/config.json",
        .config = null,
        .config_problem = null,
        .state = .init(.connecting),
        .changed_at = .init(0),
        .synced_at = .init(0),
        .transport = undefined,
        .task = null,
    };
    errdefer self.arena.deinit();

    self.start() catch |err| {
        std.log.err("Failed to start syncing: {}", .{err});
        self.config_problem = try std.fmt.allocPrint(
            self.arena.allocator(),
            "Couldn't start syncing with {s}: {t}",
            .{ self.config_path, err },
        );
    };
}

pub fn deinit(self: *Syncer) void {
    if (self.task) |*task| {
        task.cancel(self.io);
        self.transport.deinit(self.io);
    }
    self.arena.deinit();
}

pub fn status(self: *const Syncer) ?Status {
    if (self.config_problem != null) {
        return .failed;
    }
    if (self.config == null) {
        return null;
    }
    return switch (self.state.load(.acquire)) {
        .connecting, .not_running => .offline,
        .synced => if (self.synced_at.load(.acquire) < self.changed_at.load(.acquire)) .syncing else .synced,
        .failed, .key_denied, .key_missing, .socket_denied, .untrusted => .failed,
    };
}

pub fn problem(self: *const Syncer) ?[]const u8 {
    if (self.config_problem) |config_problem| {
        return config_problem;
    }
    return switch (self.state.load(.acquire)) {
        .connecting, .synced => null,
        .failed => "Couldn't sync with beelding on this computer. Budge will keep trying.",
        .key_denied => "You don't have permission to read this computer's beelding key.",
        .key_missing => "This computer's beelding key doesn't exist.",
        .not_running => "Beelding isn't running on this computer.",
        .socket_denied => "You don't have permission to connect to beelding on this computer.",
        .untrusted => "Beelding on this computer is using a different key.",
    };
}

pub fn note_change(self: *Syncer) void {
    self.changed_at.store(self.now(), .release);
}

fn start(self: *Syncer) !void {
    const arena = self.arena.allocator();
    const contents = Io.Dir.cwd().readFileAlloc(self.io, self.config_path, arena, .unlimited) catch |err| {
        if (err == error.FileNotFound) {
            return;
        }
        return err;
    };
    const config = try std.json.parseFromSliceLeaky(Config, arena, contents, .{});
    self.config = config;
    self.transport = try .init_client(config.uds_path);
    self.task = try self.io.concurrent(run, .{self});
}

fn run(self: *Syncer) void {
    while (true) {
        const before = self.status();
        const previous = self.state.load(.acquire);
        const state: State = if (self.sync()) .synced else |err| switch (err) {
            error.Canceled => return,
            error.KeyDenied => .key_denied,
            error.KeyMissing => .key_missing,
            error.NotRunning => .not_running,
            error.SocketDenied => .socket_denied,
            error.UnexpectedPeer => .untrusted,
            else => blk: {
                if (previous != .failed) {
                    std.log.err("Failed to sync: {}", .{err});
                }
                break :blk .failed;
            },
        };
        self.state.store(state, .release);
        if (state != previous or self.status() != before) {
            dvui.refresh(self.window, @src(), null);
        }
        self.io.sleep(.fromSeconds(1), .awake) catch return;
    }
}

fn sync(self: *Syncer) !void {
    const started_at = self.now();
    const profile = Profile.load(self.io, self.config.?.private_key_path, &.{}) catch |err| return switch (err) {
        error.AccessDenied, error.PermissionDenied => error.KeyDenied,
        error.MissingPrivateKey => error.KeyMissing,
        else => err,
    };
    const connection = self.transport.interface.dial(self.gpa, self.io, null) catch |err| return switch (err) {
        error.AccessDenied, error.PermissionDenied => error.SocketDenied,
        error.ConnectionRefused, error.FileNotFound => error.NotRunning,
        else => err,
    };
    defer connection.close(self.io);

    const protocol: Sync = .{};
    try protocol.run(self.io, .{
        .allocator = self.gpa,
        .profile = profile,
        .storage = self.storage,
    }, connection, .dialer, profile.key_pair.public_key);
    self.synced_at.store(started_at, .release);
}

fn now(self: *const Syncer) i64 {
    return @intCast(Io.Timestamp.now(self.io, .awake).nanoseconds);
}
