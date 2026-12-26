const Syncer = @This();

const std = @import("std");
const Ed25519 = std.crypto.sign.Ed25519;
const Io = std.Io;

const beelding = @import("beelding");
const Node = beelding.Node;
const Profile = beelding.Profile;
const Storage = beelding.interfaces.Storage;
const StreamSync = beelding.components.sync.StreamSync;
const Sync = beelding.interfaces.Sync;
const TcpTransport = beelding.components.transport.TcpTransport;
const UdpDiscovery = beelding.components.discovery.UdpDiscovery;
const dvui = @import("dvui");

const SSH_KEY_TYPE = "ssh-ed25519";
const SSH_KEY_PREFIX = "\x00\x00\x00\x0b" ++ SSH_KEY_TYPE ++ "\x00\x00\x00\x20";
const SSH_KEY_WIDTH = SSH_KEY_PREFIX.len + Ed25519.PublicKey.encoded_length;

arena: std.heap.ArenaAllocator,
io: Io,
window: *dvui.Window,
config_path: []const u8,
public_key: ?[]const u8,
devices: []Device,
problem: ?[]const u8,
changed_at: std.atomic.Value(i64),
discovery: UdpDiscovery,
transport: TcpTransport,
stream: StreamSync,
interface: Sync,
node: ?*Node,

pub const Status = enum {
    offline,
    syncing,
    synced,
    failed,
};

pub const Device = struct {
    name: []const u8,
    address: Io.net.IpAddress,
    public_key: Ed25519.PublicKey,
    is_connected: std.atomic.Value(bool) = .init(false),
    synced_at: std.atomic.Value(i64) = .init(0),
};

const Config = struct {
    private_key_path: ?[]const u8 = null,
    port: u16 = 45171,
    devices: []const struct {
        name: []const u8,
        address: []const u8,
        public_key: []const u8,
    },
};

pub fn init(
    self: *Syncer,
    process: std.process.Init,
    window: *dvui.Window,
    storage: *Storage,
    data_directory: []const u8,
) !void {
    self.* = .{
        .arena = .init(process.gpa),
        .io = process.io,
        .window = window,
        .config_path = undefined,
        .public_key = null,
        .devices = &.{},
        .problem = null,
        .changed_at = .init(0),
        .discovery = undefined,
        .transport = undefined,
        .stream = undefined,
        .interface = .{
            .vtable = &.{
                .definition = &definition,
                .listen = &listen,
                .sync = &sync,
            },
        },
        .node = null,
    };
    errdefer self.arena.deinit();

    self.config_path = try default_config_path(self.arena.allocator(), process.environ_map);
    self.start(process.gpa, storage, data_directory) catch |err| {
        std.log.err("Failed to start syncing: {}", .{err});
        self.problem = self.problem orelse switch (err) {
            error.AddressInUse => "Another copy of Budge is already syncing on this computer.",
            else => try std.fmt.allocPrint(self.arena.allocator(), "Couldn't start syncing: {t}", .{err}),
        };
    };
}

pub fn deinit(self: *Syncer) void {
    if (self.node) |node| {
        node.deinit();
        self.transport.deinit(self.io);
        self.discovery.deinit(self.io);
    }
    self.arena.deinit();
}

pub fn status(self: *const Syncer) ?Status {
    if (self.problem != null) {
        return .failed;
    }
    if (self.devices.len == 0) {
        return null;
    }

    var result: Status = .offline;
    for (self.devices) |*device| {
        if (!device.is_connected.load(.acquire)) {
            continue;
        }
        if (device.synced_at.load(.acquire) < self.changed_at.load(.acquire)) {
            return .syncing;
        }
        result = .synced;
    }
    return result;
}

pub fn note_change(self: *Syncer) void {
    self.changed_at.store(self.now(), .release);
}

fn start(self: *Syncer, gpa: std.mem.Allocator, storage: *Storage, data_directory: []const u8) !void {
    const arena = self.arena.allocator();

    const maybe_config = try self.load_config();
    const private_key_path = if (maybe_config) |config| config.private_key_path else null;
    var profile = try self.load_profile(private_key_path, data_directory);
    self.public_key = try format_public_key(arena, profile.key_pair.public_key);

    const config = maybe_config orelse return;
    var devices = std.ArrayList(Device).empty;
    var addresses = std.ArrayList(Io.net.IpAddress).empty;
    var trusted_public_keys = std.ArrayList(Ed25519.PublicKey).empty;
    for (config.devices) |device| {
        const public_key = parse_public_key(device.public_key) catch |err| {
            self.problem = try std.fmt.allocPrint(arena, "The key for {s} isn't a valid ssh-ed25519 key.", .{device.name});
            return err;
        };
        const address = parse_address(device.address, config.port) catch |err| {
            self.problem = try std.fmt.allocPrint(
                arena,
                "The address for {s} isn't a Tailscale address, such as 100.101.102.103.",
                .{device.name},
            );
            return err;
        };
        if (std.mem.eql(u8, &public_key.toBytes(), &profile.key_pair.public_key.toBytes())) {
            continue;
        }
        try devices.append(arena, .{ .name = device.name, .address = address, .public_key = public_key });
        try addresses.append(arena, address);
        try trusted_public_keys.append(arena, public_key);
    }
    if (devices.items.len == 0) {
        return;
    }
    self.devices = devices.items;
    profile.trusted_public_keys = trusted_public_keys.items;

    self.discovery = try .init(gpa, self.io, try .parse("0.0.0.0", config.port), addresses.items);
    errdefer self.discovery.deinit(self.io);
    self.transport = try .init(self.io, try .parse("0.0.0.0", 0));
    errdefer self.transport.deinit(self.io);
    self.stream = .init(&self.transport.interface, .{});
    self.node = try .init(gpa, self.io, .{
        .profile = profile,
        .storage = storage,
        .discoveries = &.{&self.discovery.interface},
        .syncs = &.{&self.interface},
    });
}

fn load_config(self: *Syncer) !?Config {
    const arena = self.arena.allocator();
    const contents = Io.Dir.cwd().readFileAlloc(self.io, self.config_path, arena, .unlimited) catch |err| {
        if (err == error.FileNotFound) {
            return null;
        }
        return err;
    };
    return std.json.parseFromSliceLeaky(Config, arena, contents, .{}) catch |err| {
        self.problem = try std.fmt.allocPrint(arena, "Couldn't read {s}: {t}", .{ self.config_path, err });
        return err;
    };
}

fn load_profile(self: *Syncer, private_key_path: ?[]const u8, data_directory: []const u8) !Profile {
    const arena = self.arena.allocator();
    if (private_key_path) |path| {
        return Profile.load(self.io, path, &.{}) catch |err| {
            self.problem = try std.fmt.allocPrint(arena, "Couldn't load the key at {s}: {t}", .{ path, err });
            return err;
        };
    }
    const path = try std.fs.path.join(arena, &.{ data_directory, "device_key" });
    return try Profile.load_or_generate(self.io, path, &.{});
}

fn definition(s: *Sync) Sync.Definition {
    const self: *Syncer = @alignCast(@fieldParentPtr("interface", s));
    return self.stream.interface.definition();
}

fn listen(s: *Sync, io: Io, context: Sync.Context) Sync.Error!void {
    const self: *Syncer = @alignCast(@fieldParentPtr("interface", s));
    try self.stream.interface.listen(io, context);
}

fn sync(s: *Sync, io: Io, context: Sync.Context, peer: Sync.Peer) Sync.Error!void {
    const self: *Syncer = @alignCast(@fieldParentPtr("interface", s));
    const device = self.find_device(peer.public_key) orelse return error.UntrustedPeer;

    const before = self.status();
    defer if (self.status() != before) {
        dvui.refresh(self.window, @src(), null);
    };

    const started_at = self.now();
    errdefer device.is_connected.store(false, .release);
    if (!is_same_host(peer.source, device.address)) {
        return error.UnexpectedAddress;
    }
    try self.stream.interface.sync(io, context, peer);
    device.synced_at.store(started_at, .release);
    device.is_connected.store(true, .release);
}

fn find_device(self: *Syncer, public_key: Ed25519.PublicKey) ?*Device {
    for (self.devices) |*device| {
        if (std.mem.eql(u8, &device.public_key.toBytes(), &public_key.toBytes())) {
            return device;
        }
    }
    return null;
}

fn now(self: *const Syncer) i64 {
    return @intCast(Io.Timestamp.now(self.io, .awake).nanoseconds);
}

fn default_config_path(arena: std.mem.Allocator, environ_map: *const std.process.Environ.Map) ![]const u8 {
    if (environ_map.get("XDG_CONFIG_HOME")) |config_home| {
        if (std.fs.path.isAbsolute(config_home)) {
            return try std.fs.path.join(arena, &.{ config_home, "budge", "sync.json" });
        }
    }
    const home = environ_map.get("HOME") orelse return error.HomeNotFound;
    return try std.fs.path.join(arena, &.{ home, ".config", "budge", "sync.json" });
}

fn parse_address(string: []const u8, port: u16) error{InvalidAddress}!Io.net.IpAddress {
    const address = Io.net.Ip4Address.parse(string, port) catch return error.InvalidAddress;
    if (address.bytes[0] != 100 or address.bytes[1] & 0xc0 != 64) {
        return error.InvalidAddress;
    }
    return .{ .ip4 = address };
}

fn is_same_host(source: ?Io.net.IpAddress, expected: Io.net.IpAddress) bool {
    const address = source orelse return false;
    return address == .ip4 and std.mem.eql(u8, &address.ip4.bytes, &expected.ip4.bytes);
}

fn parse_public_key(string: []const u8) error{InvalidPublicKey}!Ed25519.PublicKey {
    var parts = std.mem.tokenizeScalar(u8, string, ' ');
    const key_type = parts.next() orelse return error.InvalidPublicKey;
    const encoded = parts.next() orelse return error.InvalidPublicKey;
    if (!std.mem.eql(u8, key_type, SSH_KEY_TYPE)) {
        return error.InvalidPublicKey;
    }

    const decoder = std.base64.standard.Decoder;
    const width = decoder.calcSizeForSlice(encoded) catch return error.InvalidPublicKey;
    if (width != SSH_KEY_WIDTH) {
        return error.InvalidPublicKey;
    }
    var bytes: [SSH_KEY_WIDTH]u8 = undefined;
    decoder.decode(&bytes, encoded) catch return error.InvalidPublicKey;
    if (!std.mem.startsWith(u8, &bytes, SSH_KEY_PREFIX)) {
        return error.InvalidPublicKey;
    }
    return Ed25519.PublicKey.fromBytes(bytes[SSH_KEY_PREFIX.len..].*) catch error.InvalidPublicKey;
}

fn format_public_key(arena: std.mem.Allocator, public_key: Ed25519.PublicKey) error{OutOfMemory}![]const u8 {
    const bytes = SSH_KEY_PREFIX.* ++ public_key.toBytes();
    return try std.fmt.allocPrint(arena, SSH_KEY_TYPE ++ " {b64}", .{&bytes});
}
