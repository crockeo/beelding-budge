# Budgeting app: starting context

Written 2026-12-24 from the beelding work, against its change `ktzrllwl` ("use SqliteStorage in CLI"). It's meant to be copied into the app's own directory. The code here was compiled and run against that version.

## What we're building

A personal budgeting app that stores its data in beelding, a Zig library for local storage that syncs between your own devices. The app is beelding's first real user, so part of its purpose is to show what beelding still lacks.

**Decided**
- Written in Zig, and runs only on computers for now. Other platforms may come later.
- Lists transactions ordered by date.
- Signing keys are generated ahead of time, and the program is configured with Nix.
- The app builds its own index keys. Beelding only sorts the bytes it's given.
- Shared helpers go into beelding only once the app shows they're needed.

**Not decided**
- The interface: terminal, desktop window, local web page or command line.
- The data model: accounts, categories, budgets, transfers, recurring items, currencies.
- How transactions get in: typed, imported from CSV, or fetched from a bank.
- The app's name and directory.

## Working preferences

- Go one small piece at a time: outline it, agree, build it, review it, commit. Don't start building while a question is still being discussed.
- Do exactly what was asked, and no extras.
- No code comments unless asked for.
- No constants at the top of a file unless they're used more than once.
- Don't add tests to the repo this early unless asked. Check work with throwaway programs instead.
- Order fields, functions and types by importance, then dependency, then alphabetically.
- Version control is jj. Never add a co-author line to commits.

## Setup

- **Zig 0.16.0**, the version beelding uses. Other repos here use 0.17.1, which beelding hasn't been moved to.
- **SQLite** must be in the dev shell, because beelding links it. Beelding's `flake.nix` can be copied as a starting point: it has both.

`build.zig.zon` needs beelding as a dependency. Adjust the path:

```zig
.dependencies = .{
    .beelding = .{ .path = "../beelding" },
},
```

`build.zig`:

```zig
const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const beelding = b.dependency("beelding", .{ .target = target, .optimize = optimize });
    const exe = b.addExecutable(.{
        .name = "budget",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "beelding", .module = beelding.module("beelding") }},
        }),
    });
    b.installArtifact(exe);
}
```

## How beelding stores things

- **Everything is a `Block`:** `id`, `modified_at`, `kind`, `version` and `contents`. Beelding never looks inside `contents`; the app chooses the format. JSON is used below.
- **`kind`** says what a block is, such as `budget:transaction` or `budget:account`. **`version`** is the app's own format version.
- **Deleting** means setting `contents` to null. The block stays, so the delete can sync, but it drops out of the app's indexes.
- **Indexes** are declared by the app when it opens storage. Each has a function that turns a block into bytes to sort by. Changing an index's `version` rebuilds it on the next start.
- **Transactions** come from `begin(io, .read)` or `begin(io, .write)`. Always `defer tx.deinit(io)`: it rolls back anything not committed.
- **Results** from `get` and `query` should go in an arena, which frees them all at once.
- **`storage.wait(io, sequence)`** blocks until something newer is committed, including by sync, and returns the latest sequence. Use it to refresh the screen.

## Working example

```zig
const std = @import("std");
const Io = std.Io;

const beelding = @import("beelding");
const SqliteStorage = beelding.components.storage.SqliteStorage;
const Storage = beelding.interfaces.Storage;
const UUID = beelding.UUID;

const Transaction = struct {
    account_id: UUID,
    date: []const u8,
    cents: i64,
    description: []const u8,
};

const by_date = Storage.Index{
    .name = "transactions_by_date",
    .version = 1,
    .kind = "budget:transaction",
    .key = date_key,
};

const by_account = Storage.Index{
    .name = "transactions_by_account",
    .version = 1,
    .kind = "budget:transaction",
    .key = account_key,
};

fn date_key(arena: std.mem.Allocator, block: *const Storage.Block) Storage.Error!?[]const u8 {
    const transaction = parse(arena, block) orelse return null;
    return transaction.date;
}

fn account_key(arena: std.mem.Allocator, block: *const Storage.Block) Storage.Error!?[]const u8 {
    const transaction = parse(arena, block) orelse return null;
    return try std.mem.concat(arena, u8, &.{ &transaction.account_id.as_bytes(), transaction.date });
}

fn parse(arena: std.mem.Allocator, block: *const Storage.Block) ?Transaction {
    const contents = block.contents orelse return null;
    return std.json.parseFromSliceLeaky(Transaction, arena, contents, .{ .ignore_unknown_fields = true }) catch null;
}

fn save(arena: std.mem.Allocator, io: Io, storage: *Storage, id: UUID, value: ?Transaction) !void {
    const tx = try storage.begin(io, .write);
    defer tx.deinit(io);

    var modified_at = Io.Timestamp.now(io, .real);
    const existing = try tx.get(arena, io, &.{id});
    if (existing.len > 0) {
        modified_at.nanoseconds = @max(modified_at.nanoseconds, existing[0].block.modified_at.nanoseconds + 1);
    }

    try tx.set(io, &.{.{
        .id = id,
        .modified_at = modified_at,
        .kind = "budget:transaction",
        .version = 1,
        .contents = if (value) |v| try std.json.Stringify.valueAlloc(arena, v, .{}) else null,
    }});
    try tx.commit(io);
}

fn list(arena: std.mem.Allocator, io: Io, storage: *Storage, query: Storage.Query) ![]const Storage.Entry {
    const tx = try storage.begin(io, .read);
    defer tx.deinit(io);
    return try tx.query(arena, io, query);
}

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const io = init.io;

    var sqlite = try SqliteStorage.init(init.gpa, "budget.db", &.{ by_date, by_account });
    defer sqlite.deinit();
    const storage = &sqlite.interface;

    const account = UUID.v7(io);
    const coffee = UUID.v7(io);
    const rent = UUID.v7(io);
    try save(arena, io, storage, rent, .{ .account_id = account, .date = "2026-12-01", .cents = -120000, .description = "Rent" });
    try save(arena, io, storage, coffee, .{ .account_id = account, .date = "2026-12-24", .cents = -450, .description = "Coffee" });
    try save(arena, io, storage, coffee, .{ .account_id = account, .date = "2026-12-23", .cents = -500, .description = "Coffee" });

    const newest_first = try list(arena, io, storage, .{
        .index = by_date.name,
        .from = "2026-12-01",
        .to = "2027-01-01",
        .order = .descending,
        .limit = 50,
    });
    for (newest_first) |entry| {
        const transaction = parse(arena, &entry.block) orelse continue;
        std.log.info("{s} {d} {s}", .{ transaction.date, transaction.cents, transaction.description });
    }

    try save(arena, io, storage, coffee, null);
    const prefix = &account.as_bytes();
    const in_account = try list(arena, io, storage, .{
        .index = by_account.name,
        .from = prefix,
        .to = try std.mem.concat(arena, u8, &.{ prefix, "\xff" }),
    });
    std.log.info("{d} left in the account", .{in_account.len});
}
```

## Rules the app must follow

- **Date every edit after the version it replaces**, as `save` does. The newest `modified_at` wins when syncing, so with a plain clock reading, a device whose clock runs fast could silently undo a later edit.
- **Return null from a key function when a block can't be read.** A newer version of the app on another device may sync something this one doesn't understand.
- **Raise an index's `version` whenever its key function changes.** Keys are saved, so old ones would otherwise stay.
- **Make sure keys sort as bytes.** `YYYY-MM-DD` text does. Integers need big-endian, and negative ones need more care. `notes/index_key.zig` in beelding has a tested implementation to copy if needed.
- **Keep transactions short**, and never open a second one in the same task while holding the first. It can deadlock.
- **Store money as whole cents**, not as a floating-point number.

## Things to design around

- **The last edit wins for a whole block.** If two devices edit different fields of the same transaction while apart, one edit is lost. Keep blocks small, and don't store a list of transactions or a running balance in one block.
- **Work out totals from the transactions.** Beelding has no sums. Reading a range and adding it up should be fine for one person's data: with 50,000 blocks, a page of 50 took about 0.14ms.
- **An old version of the app can drop new fields.** It ignores fields it doesn't know, so saving an edit would lose them. Consider refusing to edit blocks with a higher `version`.
- **Each commit takes about 4ms** because it waits for the disk. Put a bulk import in one transaction, or a few.

## Adding sync later

The app works fully without this. When a second device is ready, create a `Node` next to the storage:

```zig
const profile = try Profile.load_or_generate(init.io, private_key_path, trusted_public_keys);

var discovery = try UdpDiscovery.init(init.gpa, init.io, try .parse("0.0.0.0", 45171), &.{
    try .parse("255.255.255.255", 45171),
});
defer discovery.deinit(init.io);

var transport = try TcpTransport.init(init.io, try .parse("0.0.0.0", 0));
defer transport.deinit(init.io);

var sync = StreamSync.init(&transport.interface, .{});

const node = try Node.init(init.gpa, init.io, .{
    .profile = profile,
    .storage = storage,
    .discoveries = &.{&discovery.interface},
    .syncs = &.{&sync.interface},
});
defer node.deinit();
```

`Node`, `Profile` and the components all come from `beelding`: `components.discovery.UdpDiscovery`, `components.transport.TcpTransport` and `components.sync.StreamSync`.

**Before using it with real data on several devices**
- **Keys made with `ssh-keygen` can't be loaded yet**, so the Nix plan needs beelding note 05 first. A missing key file isn't an error either: a new key is generated, which no other device trusts.
- **Traffic is signed but not encrypted** (note 06). Only sync over a trusted network or Tailscale.
- **Devices find each other by local broadcast**, or from a fixed list of addresses. There's no automatic Tailscale lookup.
- **Restoring an old database backup** can make other devices skip new changes (note 01).

## Where to look in beelding

- `src/interfaces/Storage.zig`: the whole storage API
- `src/main.zig`: a small complete program that uses storage and sync
- `src/components/storage/test_suite.zig`: how storage behaves in edge cases
- `notes/README.md`: what's left to do, in order. It isn't in git, so it exists only on this machine.

## Suggested first step

Decide on the interface, then build the smallest useful version: add a transaction, list a month newest first, and edit or delete one. Add accounts and categories after that.
