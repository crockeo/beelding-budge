# Budge on beelding

A local-first version of budge for computers: a native window over beelding's storage. It ports the core budgeting mechanics only.

`budgeting-app-context.md` covers how beelding works and the working preferences. It predates these decisions, so this file wins where they differ (such as the Zig version).

## Decisions

- **Interface:** a native window using dvui with its SDL3 backend.
- **Toolchain:** Zig 0.17.1, with the Nix setup copied from beelding.
- **dvui version:** a pinned commit from its main branch. The latest release, v0.5.0, targets Zig 0.16.
- **Dev shell:** beelding's, plus `LD_LIBRARY_PATH` on Linux, because SDL loads its Wayland and OpenGL libraries at runtime.
- **Known download problem:** on 2026-12-24, GitLab served SDL's `libdecor-0.2.5.tar.gz` as bzip2, which Zig can't unpack (`ReadFailed`). If a new machine hits this, extract it with `tar xf` and run `zig fetch <extracted folder>`. Zig still checks the pinned hash.
- **Sync:** not in the first version, but the data is designed so that adding it needs no migration.
- **Existing budge data:** not imported. That may come later.
- **Left out:** currencies, Stripe, users, dashboards, and general recurrence rules and offsets.

## Interface

It copies the layout, colors and fonts of budge's web app: a 640px column, with the Home, Settings and month tabs at the bottom of every page.

- **Back:** the web app relies on the browser, so pages have a faint "Back" at the top left. Escape and the mouse's back button also work.
- **Sync status:** left out until there is sync. Its place is the top right.
- **Settings:** shows where the data is stored. Budge's own settings (currency and logout) aren't ported.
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

### Staying ready for sync

- Date every edit after the version it replaces, as `save` does in the context file.
- Refuse to edit a block whose `version` is newer than the app knows.
- Treat blocks that can't be read as absent, without deleting or replacing them.
- Reload when `storage.wait` reports a change, rather than after each local edit. Synced changes will then appear the same way.
- Keep the storage in one place, so a beelding `Node` can be created next to it later.

## Steps

All done on 2026-12-24.

1. **Scaffold:** Nix files, build files, and an empty window.
2. **Budgeting math:** dates, spreading, available today and remaining this month. No storage or interface.
3. **Storage:** the three block kinds, the index, and create, edit, delete and list.
4. **Recurring transactions:** derived ids, and filling in missing months.
5. **Home screen:** both numbers for each category, and the form for adding a transaction.
6. **Transactions:** the list, with editing and deleting.
7. **Categories:** the list, with adding, renaming and soft-deleting.
8. **Recurring transactions screen:** the list, with adding, editing and deleting.
9. **Restyle:** match budge's web app.

## Later

- Sync. See "Adding sync later" in the context file, and beelding notes 05 (keys) and 06 (encryption) first.
- Restoring deleted categories.
- Importing data from budge.
