const dvui = @import("dvui");

pub const dvui_app: dvui.App = .{
    .config = .{ .options = .{
        .size = .{ .w = 480, .h = 720 },
        .title = "Budge",
        .app = "budge",
        .org = "net.crockeo",
    } },
    .frameFn = frame,
};
pub const main = dvui.App.main;
pub const panic = dvui.App.panic;

fn frame() !dvui.App.Result {
    dvui.label(@src(), "Budge", .{}, .{ .font = .theme(.title), .gravity_x = 0.5, .gravity_y = 0.5 });
    return .ok;
}
