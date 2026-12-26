# Budge on beelding

A local-first version of budge for computers: a native window over beelding's storage. It ports the core budgeting mechanics only.

`budgeting-app-context.md` covers how beelding works and the working preferences. It predates these decisions, so this file wins where they differ (such as the Zig version).

## Decisions

- **Interface:** a native window using dvui with its SDL3 backend.
- **Toolchain:** Zig 0.17.1, with the Nix setup copied from beelding.
- **dvui version:** a pinned commit from its main branch. The latest release, v0.5.0, targets Zig 0.16.
- **Dev shell:** beelding's, plus `LD_LIBRARY_PATH` on Linux, because SDL loads its Wayland and OpenGL libraries at runtime.
- **Package:** `nix build` makes the app, `budge-import` and a launcher entry, for Linux only. It uses the same bundled libraries as the dev build.
- **Updating the package:** it uses the beelding commit pinned in `flake.lock`, while the dev build uses `../beelding`. After pushing beelding, run `nix flake update beelding`. After changing dependencies in `build.zig.zon`, set `outputHash` in `package.nix` to `lib.fakeHash`, build, and copy in the hash from the error.
- **Known download problem:** on 2026-12-24, GitLab served SDL's `libdecor-0.2.5.tar.gz` as bzip2, which Zig can't unpack (`ReadFailed`). If a new machine hits this, extract it with `tar xf` and run `zig fetch <extracted folder>`. Zig still checks the pinned hash. The package avoids this by using nixpkgs' copy.
- **Sync:** through beelding, directly between devices over Tailscale.
- **Existing budge data:** copied over with `budge-import`, as often as needed.
- **Switching over:** both apps run side by side, entering transactions only in budge, until this one has proven it doesn't lose data and there's a web or mobile version.
- **Devices:** all on Tailscale, which covers encryption and syncing away from home. Trusted devices are set in Nix.
- **Backups:** left to beelding. A safe restore must replace the storage id, and is needed before switching over.
- **Left out:** currencies, Stripe, users, dashboards, and general recurrence rules and offsets.

## Interface

It copies the layout, colors and fonts of budge's web app: a 640px column, with the Home, Settings and month tabs at the bottom of every page.

- **Back:** the web app relies on the browser, so pages have a faint "Back" at the top left. Escape and the mouse's back button also work.
- **Sync status:** at the top right, and hidden if no other devices are set up. "Synced!" means every connected device has the latest changes, and "Offline" means none are connected.
- **Settings:** shows where the data is stored, this computer's key, and the other devices. Budge's own settings (currency and logout) aren't ported.
- **Transactions:** lists only Primary's, without recurring ones, as budge does. The rest are on their category's or recurring transaction's page. Transactions whose recurring transaction was deleted are listed here, so they stay reachable.
- **Time of day:** read from the UUIDv7 id, when its local date matches the transaction's. Recurring ones show only the date.
- **Fonts:** `src/assets/fonts` has Merriweather, and the Latin, Greek and Cyrillic parts of Noto Sans CJK. Each sans file is adjusted for one text size, because dvui rounds letter widths to whole pixels. The widths are those of the thinnest weight, which is what the browser uses. Other scripts show as missing characters.
- **Icons:** Font Awesome Free 6.7.2, converted to dvui's TVG format. Licenses are next to the files.

## Budgeting rules

- A transaction belongs to one category, or to none, which is shown as "Primary".
- Amounts are whole cents. Spending is positive, income and funding are negative.
- A balance is minus the sum of everything ever recorded in the category, so leftovers and overspending roll over.
- Recurring transactions happen on the 1st of each month and spread evenly over that month.
- **Available today** counts the part of each spread transaction accrued so far, including today: `cents * (day + 1) / total_days`, where `day` is the days since it began. It counts nothing before the start date, and everything from `amortized_until` onward.
- **Remaining this month** counts transactions from recurring ones in full, and all others as above.

## Data

Stored in `$XDG_DATA_HOME/budge/budge.db`, or `~/.local/share/budge/budge.db` if that isn't set.

Every block's `contents` is JSON.

| Kind | Fields |
|---|---|
| `budge:category` | `name`, `deleted` |
| `budge:recurring` | `description`, `cents`, `category_id?`, `start_month` |
| `budge:transaction` | `description`, `cents`, `category_id?`, `date`, `amortized_until?`, `recurring_id?` |

- `date` and `amortized_until` are local calendar dates, `YYYY-MM-DD`. `start_month` is `YYYY-MM`.
- UUIDv7 ids keep manually entered transactions from the same day in creation order.
- One index per kind: transactions by date, recurring transactions by description, and categories by name. The text ones ignore case.

### Deleting

- **Categories** set `deleted` to true and keep their contents. Beelding's own delete clears `contents`, which would lose the name.
- Transactions and recurring transactions in a deleted category are left untouched, and hidden along with it.
- A category id with no block yet counts as Primary, so nothing is hidden by mistake while syncing.
- **Transactions and recurring transactions** use beelding's delete. Deleting a recurring transaction keeps the transactions it already created.

### Recurring transactions

On launch, when the local date changes, and after recurring transactions or categories change, create any missing transaction for each month from `start_month` to now.

- **The id is derived** from the recurring id and the month, so two devices create the same block.
- **Any existing block is skipped**, including a deleted one, so a deleted occurrence stays deleted.
- **`modified_at` is 200 years before the recurring transaction's own**, so a device that catches up late can't overwrite an edit. If two devices generate from different versions, the newer one wins.
- **Deleted categories are skipped.** If one is restored, the missing months are filled in.
- **Editing** a recurring transaction also updates its latest existing transaction, as budge does.

### Importing from budge

1. In budge, run `python -m scripts.export_user --remote --email <email> --output <file>`. It only reads.
2. Run `budge-import <file>`, then reopen the app if it was open.
3. Run `budge-import --check <file>` at any time to compare without changing anything. Checking an old export shows whether anything was lost since.

- **Ids and modified times** are kept, so importing again only brings over what changed in budge. An edit made here since then stays, and is reported.
- **Recurring transactions' ids** are translated to the derived ones. If a month has several, the one with the lowest id gets the derived id and the others keep theirs.
- **Months missing in budge** before the rule's next date are marked deleted, so they aren't created again. Later ones are left for this app to create, because budge can be behind. Importing again replaces those with budge's.
- **Dates** of recurring transactions are read in UTC, as budge writes them. All others use the computer's time zone, so import and check in the same one.
- **Amounts** are the ones in the home currency. The originals aren't imported.
- **Nothing is imported** if a rule isn't monthly on the 1st, or if currencies are mixed.
- **Available today** is up to about 3% of a month's recurring amounts ahead in budge, early in the month. West of UTC it starts spreading them on the last day of the month before.

### Rules sync relies on

- Date every edit after the version it replaces, as `save` does in the context file.
- Refuse to edit a block whose `version` is newer than the app knows.
- Treat blocks that can't be read as absent, without deleting or replacing them.
- Reload when `storage.wait` reports a change, rather than after each local edit. Synced changes will then appear the same way.

## Sync

`src/Syncer.zig` runs a beelding `Node` next to the storage. It reads `$XDG_CONFIG_HOME/budge/sync.json`, or `~/.config/budge/sync.json`, when the app starts. The same list can go on every device, because each one skips itself. With home-manager:

```nix
xdg.configFile."budge/sync.json".text = builtins.toJSON {
  devices = [
    { name = "desktop"; address = "100.x.y.z"; public_key = "ssh-ed25519 ..."; }
    { name = "laptop"; address = "100.x.y.z"; public_key = "ssh-ed25519 ..."; }
  ];
};
```

- **Keys** are generated on first launch as `device_key`, next to the database. Settings has a button to copy the public key. Don't copy `device_key` or the database to another device, because each needs its own.
- **Existing keys** can be used by setting `private_key_path` in `sync.json` to the absolute path of an unencrypted Ed25519 key in the OpenSSH format, such as one from `ssh-keygen -t ed25519`. Budge never generates a key there: if it's missing or can't be read, syncing doesn't start and Settings shows why.
- **Addresses** are the devices' Tailscale IPv4 addresses. Any other address is refused, and so is a device that announces itself from an address other than its own, because beelding doesn't encrypt.
- **Ports:** UDP 45171 for finding devices, or the optional `port`, which must be the same everywhere. TCP uses a random port, so the firewall must trust the Tailscale interface.
- **Conflicts:** the latest edit of a record wins.
- **Both devices must be running** to sync. Nothing stores changes in between.

## Steps

1 to 9 were done on 2026-12-24, and the rest on 2026-12-25.

1. **Scaffold:** Nix files, build files, and an empty window.
2. **Budgeting math:** dates, spreading, available today and remaining this month. No storage or interface.
3. **Storage:** the three block kinds, the index, and create, edit, delete and list.
4. **Recurring transactions:** derived ids, and filling in missing months.
5. **Home screen:** both numbers for each category, and the form for adding a transaction.
6. **Transactions:** the list, with editing and deleting.
7. **Categories:** the list, with adding, renaming and soft-deleting.
8. **Recurring transactions screen:** the list, with adding, editing and deleting.
9. **Restyle:** match budge's web app.
10. **Import:** `budge-import`, and the export script in budge.
11. **Package:** a Nix package with a launcher entry.
12. **Sync:** over Tailscale, with devices from Nix and the status at the top right.

## Later

- A safe restore in beelding, before switching over.
- A web or mobile version.
- Restoring deleted categories.
