const Transactions = @This();

const App = @import("../App.zig");
const TransactionList = @import("../TransactionList.zig");
const widgets = @import("../widgets.zig");

list: TransactionList = .{},

pub fn show(self: *Transactions, app: *App) void {
    if (self.list.show_editor(app)) {
        return;
    }
    _ = widgets.header(@src(), "Transactions", null);
    self.list.show(app, .all);
}
