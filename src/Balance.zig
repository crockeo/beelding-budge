const Balance = @This();

const Date = @import("Date.zig");
const models = @import("models.zig");

available_today: i64 = 0,
remaining_this_month: i64 = 0,

pub fn add(self: *Balance, today: Date, transaction: models.Transaction) void {
    const accrued = accrued_cents(today, transaction);
    self.available_today -= accrued;
    self.remaining_this_month -= if (transaction.recurring_id != null) transaction.cents else accrued;
}

fn accrued_cents(today: Date, transaction: models.Transaction) i64 {
    const amortized_until = transaction.amortized_until orelse return transaction.cents;
    const day = today.days_since(transaction.date);
    const total_days = amortized_until.days_since(transaction.date);
    if (day < 0) {
        return 0;
    }
    if (day >= total_days) {
        return transaction.cents;
    }
    return @intCast(@divTrunc(@as(i128, transaction.cents) * (day + 1), total_days));
}
