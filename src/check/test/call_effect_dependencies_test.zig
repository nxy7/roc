//! Call effect dependencies (design.md "Checking Effects And Const Roots"): a
//! call of a function whose scheme it instantiates depends on the instance's
//! dependencies, not on the instance, and every other call depends on its
//! callee.

const std = @import("std");
const can = @import("can");
const types = @import("types");
const TestEnv = @import("./TestEnv.zig");

const ModuleEnv = can.ModuleEnv;

/// The number of effect dependencies of the top-level function `name`.
fn effectDepCount(env: *TestEnv, name: []const u8) error{TestUnexpectedResult}!usize {
    const idents = env.module_env.getIdentStoreConst();
    for (env.module_env.store.sliceDefs(env.module_env.all_defs)) |def_idx| {
        const def = env.module_env.store.getDef(def_idx);
        const pattern = env.module_env.store.getPattern(def.pattern);
        if (pattern != .assign) continue;
        if (!std.mem.eql(u8, name, idents.getText(pattern.assign.ident))) continue;
        const func = env.module_env.types.resolveVar(ModuleEnv.varFrom(def_idx)).desc.content.unwrapFunc() orelse return error.TestUnexpectedResult;
        return func.effect_deps.len();
    }
    return error.TestUnexpectedResult;
}

test "call effect dependencies - a call of a generalized local function leaves no dependency" {
    var env = try TestEnv.init("Test",
        \\outer = |_| {
        \\    inner = |_| 1.U64
        \\    inner(0)
        \\}
    );
    defer env.deinit();
    try env.assertNoErrors();
    try std.testing.expectEqual(@as(usize, 0), try effectDepCount(&env, "outer"));
}

test "call effect dependencies - a chain of nested calls leaves no dependency" {
    var env = try TestEnv.init("Test",
        \\outer = |_| {
        \\    middle = |_| {
        \\        inner = |_| 1.U64
        \\        inner(0)
        \\    }
        \\    middle(0)
        \\}
    );
    defer env.deinit();
    try env.assertNoErrors();
    try std.testing.expectEqual(@as(usize, 0), try effectDepCount(&env, "outer"));
}

test "call effect dependencies - a call of a callback argument stays a dependency" {
    var env = try TestEnv.init("Test",
        \\apply = |f, x| f(x)
    );
    defer env.deinit();
    try env.assertNoErrors();
    try std.testing.expectEqual(@as(usize, 1), try effectDepCount(&env, "apply"));
}

test "issue 13299: a diagnostic preserves the effect of an instantiated callback" {
    var env = try TestEnv.init("Test",
        \\e! : U64 => U64
        \\e! = |n| n
        \\w = |f| |x| f(x)
        \\h = w(e!)
        \\g : U64 -> U64
        \\g = h
    );
    defer env.deinit();
    try env.assertOneTypeProblemMsgContains("Type Mismatch", "U64 => U64");
}

test "call effect dependencies - a local function calling a captured callback stays a dependency" {
    var env = try TestEnv.init("Test",
        \\wrap = |f| {
        \\    inner = |x| f(x)
        \\    inner(0.U64)
        \\}
    );
    defer env.deinit();
    try env.assertNoErrors();
    try std.testing.expectEqual(@as(usize, 1), try effectDepCount(&env, "wrap"));
}

test "call effect dependencies - an unresolved method call stays a dependency" {
    var env = try TestEnv.init("Test",
        \\call_go = |x| x.go()
    );
    defer env.deinit();
    try env.assertNoErrors();
    try std.testing.expectEqual(@as(usize, 1), try effectDepCount(&env, "call_go"));
}

test "call effect dependencies - a callback stored where an effectful function is expected leaves its enclosing function generic" {
    // The stored callback calls `f`, so its function type depends on `f`'s
    // effect until it meets `() => Str`, the item type of `keep`'s list,
    // which every use of `keep` shares. Meeting that type decides the
    // callback effectful; it must not tie `f` and `n` to `keep`'s type, so
    // `show` stays generic in them and two callers with different number
    // types both check.
    var env = try TestEnv.init("Test",
        \\keep : List(() => Str) -> Str
        \\keep = |_| "kept"
        \\
        \\show = |f, n| keep([|| f(n)])
        \\
        \\small : (U8 -> Str), U8 -> Str
        \\small = |g, x| show(g, x)
        \\
        \\large : (U16 -> Str), U16 -> Str
        \\large = |g, x| show(g, x)
    );
    defer env.deinit();
    try env.assertNoErrors();
}

test "call effect dependencies - a number a stored effectful callback reads is not defaulted" {
    // A page whose prop is an effectful getter, given a getter that reads
    // another getter's number and calls `to_str` on it. `view!` must stay
    // generic in that number rather than default it to `Dec` when the module
    // is sealed, so a caller in another module can give it a `U16`.
    var page = try TestEnv.init("Page",
        \\page! : { kicker : () => Str } => Str
        \\page! = |{ kicker: kicker! }| kicker!()
        \\
        \\view! = |{ status: status! }| {
        \\    _missing = status!() == 404
        \\    page!({ kicker: || "Error ${status!().to_str()}" })
        \\}
    );
    defer page.deinit();
    try page.assertNoErrors();

    var app = try TestEnv.initWithImport("App",
        \\import Page
        \\
        \\root! : U16 => Str
        \\root! = |code| Page.view!({ status: || code })
    , "Page", &page);
    defer app.deinit();
    try app.assertNoErrors();
}

test "call effect dependencies - a lambda that meets an effectful annotation keeps its body's dependencies" {
    // `a`'s body calls `b`, a member of its recursive group whose effect is
    // still open when `a`'s lambda is checked, so the lambda's function type
    // depends on `b` until it meets `a`'s annotation. That decides the type
    // effectful and leaves it no dependencies; the lambda keeps its body's,
    // so once `b` turns out effectful, `a`'s body is known to perform an
    // effect and `a`'s name gets the warning `b`'s does.
    var env = try TestEnv.init("Test",
        \\e! : U64 => U64
        \\e! = |n| n
        \\
        \\a : U64 => U64
        \\a = |n| if n == 0 0 else b(n - 1)
        \\
        \\b = |n| {
        \\    _x = e!(n)
        \\    a(n)
        \\}
    );
    defer env.deinit();
    try env.assertLastDefTypeWithWarnings("U64 => U64", &.{ "Effectful Function Name", "Effectful Function Name" });
}
