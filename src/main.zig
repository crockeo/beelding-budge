const dvui = @import("dvui");

const App = @import("App.zig");

pub const dvui_app: dvui.App = .{
    .config = .{ .startFn = start },
    .initFn = init,
    .deinitFn = deinit,
    .frameFn = frame,
};
pub const main = dvui.App.main;
pub const panic = dvui.App.panic;

var app: *App = undefined;

fn start() dvui.App.StartOptions {
    _ = dvui.backend.c.SDL_SetAppMetadata("Budge", null, "net.crockeo.budge");
    return .{
        .size = .{ .w = 760, .h = 960 },
        .min_size = .{ .w = 360, .h = 480 },
        .title = "Budge",
        .app = "budge",
        .org = "net.crockeo",
    };
}

fn init(window: *dvui.Window) !void {
    app = try App.init(dvui.App.main_init.?, window);
}

fn deinit(_: *dvui.Window) void {
    app.deinit();
}

fn frame() !dvui.App.Result {
    try app.show();
    return .ok;
}
