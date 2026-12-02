//! Checks Roc modules with the compiler built as wasm (src/build_wasm, a
//! 32-bit compiler host whose compile-time evaluation runs in the
//! interpreter), run in bytebox: each module is `roc check`ed in memory
//! (`rocb_check`), and passes when the check finds no error and the
//! compiler doesn't trap. A native compiler checks the same modules without
//! a word, so a failure here is something only that host meets.
//!
//!     build_wasm_test --wasm-path roc_build_wasm.wasm Module.roc...
const std = @import("std");
const bytebox = @import("bytebox");

pub fn main(init: std.process.Init) anyerror!void {
    const io = init.io;
    var gpa_state = std.heap.DebugAllocator(.{}){};
    defer _ = gpa_state.deinit();
    const gpa = gpa_state.allocator();
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    var wasm_path: ?[]const u8 = null;
    var modules: std.ArrayList([]const u8) = .empty;
    var args = try init.minimal.args.iterateAllocator(arena);
    _ = args.next();
    while (args.next()) |arg| {
        if (std.mem.eql(u8, arg, "--wasm-path")) {
            wasm_path = args.next() orelse return error.MissingWasmPath;
        } else try modules.append(arena, arg);
    }
    const wasm = try std.Io.Dir.cwd().readFileAlloc(io, wasm_path orelse return error.MissingWasmPath, arena, .unlimited);

    var failed: usize = 0;
    for (modules.items) |module| {
        const outcome = try checkModule(io, gpa, arena, wasm, module);
        switch (outcome) {
            .passed => std.debug.print("ok    {s}\n", .{std.fs.path.basename(module)}),
            .failed => |log| {
                failed += 1;
                std.debug.print("FAIL  {s}\n{s}\n", .{ std.fs.path.basename(module), log });
            },
        }
    }
    std.debug.print("{d} of {d} modules checked with the compiler built as wasm\n", .{ modules.items.len - failed, modules.items.len });
    if (failed != 0) std.process.exit(1);
}

const Outcome = union(enum) { passed, failed: []const u8 };

/// `roc check` of `module` in a fresh instance of the compiler: one that
/// trapped can't be called again.
fn checkModule(io: std.Io, gpa: std.mem.Allocator, arena: std.mem.Allocator, wasm: []const u8, module: []const u8) anyerror!Outcome {
    var definition = try bytebox.createModuleDefinition(arena, .{ .debug_name = "roc_build_wasm" });
    defer definition.destroy();
    try definition.decode(wasm);
    var instance = try bytebox.createModuleInstance(.Stack, definition, gpa);
    defer instance.destroy();
    // Bytebox keeps its label count in a u16 it derives from the stack size
    // (14% of it), so this is about the largest it takes.
    try instance.instantiate(.{ .stack_size = 1024 * 448 });
    const compiler = Compiler{ .instance = instance };

    const source = try std.Io.Dir.cwd().readFileAlloc(io, module, arena, .unlimited);
    const path = try std.fmt.allocPrint(arena, "/fixtures/{s}", .{std.fs.path.basename(module)});
    if (try compiler.call("rocb_add_file", &.{ try compiler.put(path), @intCast(path.len), try compiler.put(source), @intCast(source.len) }) != 0) return error.AddFileFailed;
    const status = compiler.call("rocb_check", &.{ try compiler.put(path), @intCast(path.len) }) catch |err| {
        return .{ .failed = try std.fmt.allocPrint(arena, "{s}the compiler trapped: {s}", .{ try compiler.log(arena), @errorName(err) }) };
    };
    if (status != 0) return .{ .failed = try compiler.log(arena) };
    return .passed;
}

const Compiler = struct {
    instance: *bytebox.ModuleInstance,

    /// Call the export `name`, each of which the runner calls returns one i32.
    fn call(self: Compiler, name: []const u8, params: []const i32) anyerror!i32 {
        const handle = try self.instance.getFunctionHandle(name);
        var values: [4]bytebox.Val = undefined;
        for (params, 0..) |param, index| values[index] = .{ .I32 = param };
        var returns: [1]bytebox.Val = undefined;
        try self.instance.invoke(handle, &values, &returns, .{});
        return returns[0].I32;
    }

    /// `bytes`, copied into a buffer the compiler allocates.
    fn put(self: Compiler, bytes: []const u8) anyerror!i32 {
        const ptr = try self.call("rocb_alloc", &.{@intCast(bytes.len)});
        if (ptr == 0) return error.OutOfMemory;
        const memory = self.instance.store.getMemory(0).buffer();
        @memcpy(memory[@intCast(ptr)..][0..bytes.len], bytes);
        return ptr;
    }

    fn log(self: Compiler, arena: std.mem.Allocator) anyerror![]const u8 {
        const ptr: usize = @intCast(try self.call("rocb_log_ptr", &.{}));
        const len: usize = @intCast(try self.call("rocb_log_len", &.{}));
        return arena.dupe(u8, self.instance.store.getMemory(0).buffer()[ptr..][0..len]);
    }
};
