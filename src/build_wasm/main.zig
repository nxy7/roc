//! `roc build --target=wasm32 --opt=dev` inside a WebAssembly module, for a
//! browser: the compiler builds a program's wasm module from sources the
//! embedder hands it, with no filesystem, no threads and no LLD. The CLI's
//! own build path does the work (`buildWasmInMemory` in src/cli/main.zig);
//! this module gives it a filesystem in memory and its stdio as a log.
//!
//! The protocol, all through linear memory:
//!
//! 1. `rocb_alloc(len)` gives a buffer; the embedder writes into it.
//! 2. `rocb_add_file(path, path_len, data, data_len)` adds a source file at
//!    an absolute path (`/rocx/web/platform/Html.roc`). The bytes are
//!    copied, so the buffer can be freed with `rocb_free`.
//! 3. `rocb_set_image(kind, data, len)` gives the support image (kind 0)
//!    and the platform's host image (kind 1), each a `WasmUnitImage` a
//!    native compiler made (they take `wasm-ld -r` to make).
//! 4. `rocb_build(path, path_len)` builds the app at that path. It returns
//!    0 when a module was made: `rocb_output_ptr`/`rocb_output_len` are its
//!    bytes. Either way `rocb_log_ptr`/`rocb_log_len` are what the compiler
//!    wrote to stdout and stderr (its diagnostics). Both stay valid until
//!    the next build.
//!
//! `rocb_check(path, path_len)` is `roc check` of the file at that path: no
//! platform, no images and no output, only the log, and 0 when no report is
//! an error. Compile-time evaluation runs in it as in a build.
const std = @import("std");
const cli = @import("cli_main");
const ctx_mod = @import("ctx");
const backend = @import("backend");

const CoreCtx = ctx_mod.CoreCtx;
const Allocator = std.mem.Allocator;
const image_alignment = backend.wasm.WasmUnitImage.alignment;

const gpa: Allocator = std.heap.wasm_allocator;

/// The compiler's `std.log` lines go to the log.
pub const std_options: std.Options = .{ .logFn = logToLog };
/// `std.debug` has no threads here.
pub const std_options_debug_threaded_io: ?*std.Io.Threaded = null;
/// `std.debug` has no stderr here, so it gets an `Io` that fails every write.
pub const std_options_debug_io: std.Io = std.Io.failing;

/// A panic writes its message to the log, then traps: the embedder reads the
/// log after the trap.
pub const panic = std.debug.FullPanic(panicToLog);

fn panicToLog(message: []const u8, _: ?usize) noreturn {
    log.writer.print("panic: {s}\n", .{message}) catch {};
    @trap();
}

fn logToLog(comptime level: std.log.Level, comptime _: @EnumLiteral(), comptime format: []const u8, args: anytype) void {
    log.writer.print(level.asText() ++ ": " ++ format ++ "\n", args) catch {};
}

/// The sources, by absolute normalized path.
var files: std.StringHashMapUnmanaged([]const u8) = .empty;
var support_image: ?[]align(image_alignment.toByteUnits()) u8 = null;
var host_image: ?[]align(image_alignment.toByteUnits()) u8 = null;

/// What the last build left: its arena (which owns the output), the
/// output, and the log.
var last_arena: ?std.heap.ArenaAllocator = null;
var last_output: []const u8 = &.{};
var log: std.Io.Writer.Allocating = .init(std.heap.wasm_allocator);

/// The table of Boxy units `roc` embeds (the Builtin module's, built ahead),
/// empty here: each build lowers the Builtin module's unit itself.
export const roc_embedded_boxy_units: [0:0]u8 align(4096) = .{};
export const roc_embedded_boxy_units_len: usize = 0;

/// Whether each filesystem call is written to the log (`rocb_trace(1)`).
var trace = false;

export fn rocb_trace(on: u32) void {
    trace = on != 0;
}

fn traced(comptime what: []const u8, path: []const u8, found: bool) void {
    if (trace) log.writer.print("fs: {s} {s} -> {s}\n", .{ what, path, if (found) "yes" else "no" }) catch {};
}

export fn rocb_alloc(len: usize) ?[*]u8 {
    const bytes = gpa.alloc(u8, len) catch return null;
    return bytes.ptr;
}

export fn rocb_free(ptr: [*]u8, len: usize) void {
    gpa.free(ptr[0..len]);
}

export fn rocb_add_file(path_ptr: [*]const u8, path_len: usize, data_ptr: [*]const u8, data_len: usize) u32 {
    const path = normalize(gpa, path_ptr[0..path_len]) catch return 1;
    const data = gpa.dupe(u8, data_ptr[0..data_len]) catch return 1;
    const entry = files.getOrPut(gpa, path) catch return 1;
    if (entry.found_existing) {
        gpa.free(path);
        gpa.free(entry.value_ptr.*);
    }
    entry.value_ptr.* = data;
    return 0;
}

export fn rocb_set_image(kind: u32, data_ptr: [*]const u8, data_len: usize) u32 {
    const slot = switch (kind) {
        0 => &support_image,
        1 => &host_image,
        else => return 1,
    };
    const bytes = gpa.alignedAlloc(u8, image_alignment, data_len) catch return 1;
    @memcpy(bytes, data_ptr[0..data_len]);
    if (slot.*) |old| gpa.free(old);
    slot.* = bytes;
    return 0;
}

export fn rocb_build(path_ptr: [*]const u8, path_len: usize) u32 {
    if (last_arena) |*arena| arena.deinit();
    last_arena = std.heap.ArenaAllocator.init(gpa);
    last_output = &.{};
    log.clearRetainingCapacity();
    const arena = last_arena.?.allocator();

    const support = support_image orelse return fail("no support image: rocb_set_image(0, ...)\n");
    const host = host_image orelse return fail("no host image: rocb_set_image(1, ...)\n");
    const path = normalize(arena, path_ptr[0..path_len]) catch return fail("out of memory\n");

    var io = cli.EmbedderCliIo.create(std.Io.failing);
    io.stdout_override = &log.writer;
    io.stderr_override = &log.writer;
    var ctx = cli.EmbedderCliCtx.init(gpa, arena, &io, .build);
    ctx.core_ctx_override = .{ .ctx = null, .vtable = memory_vtable, .std_io = std.Io.failing, .gpa = gpa, .arena = arena };

    const bytes = cli.buildWasmInMemory(&ctx, .{
        .path = path,
        .target = "wasm32",
        .opt = .dev,
        .no_cache = true,
        .max_threads = 1,
        .output = "app.wasm",
    }, .{ .support = support, .host = host }) catch |err| {
        log.writer.print("roc build failed: {s}\n", .{@errorName(err)}) catch {};
        return 1;
    };
    last_output = bytes;
    return 0;
}

export fn rocb_check(path_ptr: [*]const u8, path_len: usize) u32 {
    if (last_arena) |*arena| arena.deinit();
    last_arena = std.heap.ArenaAllocator.init(gpa);
    last_output = &.{};
    log.clearRetainingCapacity();
    const arena = last_arena.?.allocator();
    const path = normalize(arena, path_ptr[0..path_len]) catch return fail("out of memory\n");

    var io = cli.EmbedderCliIo.create(std.Io.failing);
    io.stdout_override = &log.writer;
    io.stderr_override = &log.writer;
    var ctx = cli.EmbedderCliCtx.init(gpa, arena, &io, .check);
    ctx.core_ctx_override = .{ .ctx = null, .vtable = memory_vtable, .std_io = std.Io.failing, .gpa = gpa, .arena = arena };
    cli.checkInMemory(&ctx, path) catch |err| {
        log.writer.print("roc check failed: {s}\n", .{@errorName(err)}) catch {};
        return 1;
    };
    return 0;
}

export fn rocb_output_ptr() [*]const u8 {
    return last_output.ptr;
}

export fn rocb_output_len() usize {
    return last_output.len;
}

export fn rocb_log_ptr() [*]const u8 {
    return log.writer.buffered().ptr;
}

export fn rocb_log_len() usize {
    return log.writer.buffered().len;
}

fn fail(message: []const u8) u32 {
    log.writer.writeAll(message) catch {};
    return 1;
}

/// `path` as an absolute path with no `.`, `..` or repeated slashes,
/// relative to `/`.
fn normalize(allocator: Allocator, path: []const u8) Allocator.Error![]u8 {
    var parts: std.ArrayList([]const u8) = .empty;
    defer parts.deinit(allocator);
    var it = std.mem.tokenizeScalar(u8, path, '/');
    while (it.next()) |part| {
        if (std.mem.eql(u8, part, ".")) continue;
        if (std.mem.eql(u8, part, "..")) {
            _ = parts.pop();
            continue;
        }
        try parts.append(allocator, part);
    }
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    if (parts.items.len == 0) try out.append(allocator, '/');
    for (parts.items) |part| {
        try out.append(allocator, '/');
        try out.appendSlice(allocator, part);
    }
    return out.toOwnedSlice(allocator);
}

/// Whether `dir` (normalized) holds `path` (normalized) somewhere below it.
fn isBelow(dir: []const u8, path: []const u8) bool {
    if (std.mem.eql(u8, dir, "/")) return path.len > 1;
    return path.len > dir.len and std.mem.startsWith(u8, path, dir) and path[dir.len] == '/';
}

fn isDir(path: []const u8) bool {
    var it = files.keyIterator();
    while (it.next()) |key| if (isBelow(path, key.*)) return true;
    return false;
}

const memory_vtable: CoreCtx.VTable = vtable: {
    var v = CoreCtx.default(undefined, undefined, undefined).vtable;
    v.readFile = &memReadFile;
    v.readFileInto = &memReadFileInto;
    v.fileExists = &memFileExists;
    v.stat = &memStat;
    v.listDir = &memListDir;
    v.listDirTop = &memListDirTop;
    v.canonicalize = &memCanonicalize;
    v.writeStdout = &memWrite;
    v.writeStderr = &memWrite;
    break :vtable v;
};

fn lookup(path: []const u8) ?[]const u8 {
    var buffer: [4096]u8 = undefined;
    var fba = std.heap.FixedBufferAllocator.init(&buffer);
    const normal = normalize(fba.allocator(), path) catch return null;
    return files.get(normal);
}

fn memReadFile(_: ?*anyopaque, _: std.Io, path: []const u8, allocator: Allocator) CoreCtx.ReadError![]u8 {
    traced("readFile", path, lookup(path) != null);
    const data = lookup(path) orelse return error.FileNotFound;
    return allocator.dupe(u8, data) catch error.OutOfMemory;
}

fn memReadFileInto(_: ?*anyopaque, _: std.Io, path: []const u8, buffer: []u8) CoreCtx.ReadError!usize {
    traced("readFileInto", path, lookup(path) != null);
    const data = lookup(path) orelse return error.FileNotFound;
    if (data.len > buffer.len) return error.StreamTooLong;
    @memcpy(buffer[0..data.len], data);
    return data.len;
}

fn memFileExists(_: ?*anyopaque, _: std.Io, path: []const u8) bool {
    traced("fileExists", path, lookup(path) != null);
    if (lookup(path) != null) return true;
    var buffer: [4096]u8 = undefined;
    var fba = std.heap.FixedBufferAllocator.init(&buffer);
    const normal = normalize(fba.allocator(), path) catch return false;
    return isDir(normal);
}

fn memStat(_: ?*anyopaque, _: std.Io, path: []const u8) CoreCtx.StatError!CoreCtx.FileInfo {
    traced("stat", path, lookup(path) != null);
    if (lookup(path)) |data| return .{ .kind = .file, .size = data.len, .mtime_ns = 0 };
    var buffer: [4096]u8 = undefined;
    var fba = std.heap.FixedBufferAllocator.init(&buffer);
    const normal = normalize(fba.allocator(), path) catch return error.FileNotFound;
    if (isDir(normal)) return .{ .kind = .directory, .size = 0, .mtime_ns = 0 };
    return error.FileNotFound;
}

fn listBelow(path: []const u8, allocator: Allocator, top_only: bool) CoreCtx.ListError![]CoreCtx.FileEntry {
    traced("listDir", path, true);
    const dir = normalize(allocator, path) catch return error.OutOfMemory;
    var entries: std.ArrayList(CoreCtx.FileEntry) = .empty;
    var seen: std.StringHashMapUnmanaged(void) = .empty;
    defer seen.deinit(allocator);
    var it = files.keyIterator();
    while (it.next()) |key| {
        if (!isBelow(dir, key.*)) continue;
        const rest = key.*[(if (std.mem.eql(u8, dir, "/")) 1 else dir.len + 1)..];
        var parts = std.mem.splitScalar(u8, rest, '/');
        var at: usize = 0;
        while (parts.next()) |part| {
            at += part.len;
            const is_last = parts.peek() == null;
            const sub = rest[0..at];
            at += 1;
            const full = std.fmt.allocPrint(allocator, "{s}/{s}", .{ if (std.mem.eql(u8, dir, "/")) "" else dir, sub }) catch return error.OutOfMemory;
            const entry = seen.getOrPut(allocator, full) catch return error.OutOfMemory;
            if (!entry.found_existing) {
                entries.append(allocator, .{ .path = full, .kind = if (is_last) .file else .directory }) catch return error.OutOfMemory;
            }
            if (top_only) break;
        }
    }
    return entries.toOwnedSlice(allocator) catch error.OutOfMemory;
}

fn memListDir(_: ?*anyopaque, _: std.Io, path: []const u8, allocator: Allocator) CoreCtx.ListError![]CoreCtx.FileEntry {
    return listBelow(path, allocator, false);
}

fn memListDirTop(_: ?*anyopaque, _: std.Io, path: []const u8, allocator: Allocator) CoreCtx.ListError![]CoreCtx.FileEntry {
    return listBelow(path, allocator, true);
}

fn memCanonicalize(_: ?*anyopaque, _: std.Io, path: []const u8, allocator: Allocator) CoreCtx.CanonicalizeError![]const u8 {
    traced("canonicalize", path, lookup(path) != null);
    const normal = normalize(allocator, path) catch return error.OutOfMemory;
    if (files.get(normal) == null and !isDir(normal)) {
        allocator.free(normal);
        return error.FileNotFound;
    }
    return normal;
}

fn memWrite(_: ?*anyopaque, _: std.Io, bytes: []const u8) CoreCtx.StdioError!void {
    log.writer.writeAll(bytes) catch return error.IoError;
}
