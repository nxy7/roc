//! A literal belongs to the scope that owns its type variable, which is not
//! always the scope it is written in. A nested lambda that passes a numeral to
//! a function it captured from its enclosing function gives the numeral the
//! type of that function's argument, so the numeral belongs to the enclosing
//! function, whose type shows it: the nested lambda's generalization boundary
//! must not default it.

const std = @import("std");
const TestEnv = @import("TestEnv.zig");

/// Expect the rendered types of the module's numerals' targets, in the order
/// the module's literal plans list them.
fn expectNumeralTargets(env: *TestEnv, expected: []const []const u8) TestEnv.TestEnvError!void {
    var index: usize = 0;
    for (env.module_env.store.literalDispatchPlans()) |plan| {
        if (plan.dispatchKind() != .numeral) continue;
        try std.testing.expect(index < expected.len);
        try env.type_writer.write(@fromBackingInt(plan.target_var), .wrap);
        try std.testing.expectEqualStrings(expected[index], env.type_writer.get());
        index += 1;
    }
    try std.testing.expectEqual(expected.len, index);
}

test "a numeral a nested lambda passes to a captured function stays generic" {
    var env = try TestEnv.init("Test",
        \\v = |f| {
        \\    k = || f(1)
        \\    k()
        \\}
        \\
        \\small : (U8 -> Str) -> Str
        \\small = |g| v(g)
        \\
        \\large : (U16 -> Str) -> Str
        \\large = |g| v(g)
    );
    defer env.deinit();
    try env.assertDefType("v", "(a -> b) -> b where [a.from_numeral : Numeral -> Try(a, [InvalidNumeral(Str)])]");
}

test "a numeral an effectful nested lambda passes to a captured function stays generic" {
    var env = try TestEnv.init("Test",
        \\v! = |f!| {
        \\    k! = || f!(1)
        \\    k!()
        \\}
        \\
        \\small! : (U8 => Str) => Str
        \\small! = |g!| v!(g!)
        \\
        \\large! : (U16 => Str) => Str
        \\large! = |g!| v!(g!)
    );
    defer env.deinit();
    try env.assertDefType("v!", "(a -> b) -> b where [a.from_numeral : Numeral -> Try(a, [InvalidNumeral(Str)])]");
}

test "a numeral a nested lambda passes to a captured function beside its own argument stays generic" {
    var env = try TestEnv.init("Test",
        \\v = |f| {
        \\    k = |x| f(x, 1)
        \\    k(2)
        \\}
        \\
        \\small : (U8, U8 -> Str) -> Str
        \\small = |g| v(g)
        \\
        \\large : (U8, U16 -> Str) -> Str
        \\large = |g| v(g)
    );
    defer env.deinit();
    try env.assertNoErrors();
}

test "a numeral a nested lambda passes to a captured function stays generic for another module" {
    var library = try TestEnv.init("A",
        \\A := [].{
        \\    v = |f| {
        \\        k = || f(1)
        \\        k()
        \\    }
        \\}
    );
    defer library.deinit();
    try library.assertNoErrors();

    var env = try TestEnv.initWithImport("B",
        \\import A
        \\
        \\small : (U8 -> Str) -> Str
        \\small = |g| A.v(g)
    , "A", &library);
    defer env.deinit();
    try env.assertNoErrors();
}

test "a numeral a nested lambda keeps to itself is still defaulted to Dec" {
    var env = try TestEnv.init("Test",
        \\v = |f| {
        \\    k = || f(1.to_str())
        \\    k()
        \\}
        \\
        \\five = 5
    );
    defer env.deinit();
    try env.assertDefType("v", "(Str -> a) -> a");
    try env.assertDefType("five", "Dec");
    try expectNumeralTargets(&env, &.{ "Dec", "Dec" });
}
