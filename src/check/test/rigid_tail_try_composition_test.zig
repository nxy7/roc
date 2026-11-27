//! A `?` source row whose tail is an annotation's rigid row variable
//! (design.md "Try Return-Row Composition").
//!
//! A callback parameter annotated `I64 -> Try({}, [DbErr(Str), ..others])` in
//! a function whose result is `Try({}, [NotFound, DbErr(Str), ..others])` has
//! an error row the result includes: its tags are listed there and its rigid
//! tail is the result's own. A `?` on it, or the callback's call as the body's
//! value, composes into that result beside the function's own `NotFound`, as
//! a tagless `..others` source and a closed `[DbErr(Str)]` source already do.
//! A result that does not carry the source's rigid tail is still rejected: the
//! callback may fail with any tag the caller chose.

const TestEnv = @import("./TestEnv.zig");

test "rigid tail - a ? on a callback whose row ends in the result's rigid tail composes beside the function's own tag" {
    const src =
        \\save : (I64 -> Try({}, [DbErr(Str), ..others])) -> Try({}, [NotFound, DbErr(Str), ..others])
        \\save = |step| {
        \\    step(1)?
        \\    Err(NotFound)
        \\}
    ;

    var test_env = try TestEnv.init("Test", src);
    defer test_env.deinit();

    try test_env.assertNoErrors();
    try test_env.assertDefType("save", "(I64 -> Try({}, [DbErr(Str), ..others])) -> Try({}, [DbErr(Str), NotFound, ..others])");
}

test "rigid tail - the callback's call as the body's value composes beside a ? of the function's own" {
    const src =
        \\lookup : I64 -> Try(I64, [NotFound])
        \\lookup = |n| if n == 0 Err(NotFound) else Ok(n)
        \\
        \\save : (I64 -> Try({}, [DbErr(Str), ..others])) -> Try({}, [NotFound, DbErr(Str), ..others])
        \\save = |step| {
        \\    n = lookup(1)?
        \\    step(n)
        \\}
    ;

    var test_env = try TestEnv.init("Test", src);
    defer test_env.deinit();

    try test_env.assertNoErrors();
    try test_env.assertDefType("save", "(I64 -> Try({}, [DbErr(Str), ..others])) -> Try({}, [DbErr(Str), NotFound, ..others])");
}

test "rigid tail - an unannotated lambda's composed result takes the rigid tail of a captured callback's row" {
    // The shape of a database transaction's body: the lambda `?`s a call
    // whose row is open, the captured callback, and its own tag.
    const src =
        \\run : Str -> Try(U64, [DbErr(Str), ..others])
        \\run = |sql| if sql == "" Err(DbErr("empty")) else Ok(1)
        \\
        \\transaction : ({} -> Try(a, [DbErr(Str), ..others])) -> Try(a, [DbErr(Str), ..others])
        \\transaction = |body| body({})
        \\
        \\save : I64, (I64 -> Try({}, [DbErr(Str), BadRow(Str), ..others])) -> Try({}, [NotFound, DbErr(Str), BadRow(Str), ..others])
        \\save = |id, step|
        \\    transaction(|{}| {
        \\        n = run("update")?
        \\        if n == 0 {
        \\            Err(NotFound)
        \\        } else {
        \\            step(id)?
        \\            Ok({})
        \\        }
        \\    })
    ;

    var test_env = try TestEnv.init("Test", src);
    defer test_env.deinit();

    try test_env.assertNoErrors();
}

test "rigid tail - control: a tagless rigid callback row composes beside the function's own tag" {
    const src =
        \\save : (I64 -> Try({}, e)) -> Try({}, [NotFound, ..e])
        \\save = |step| {
        \\    step(1)?
        \\    Err(NotFound)
        \\}
    ;

    var test_env = try TestEnv.init("Test", src);
    defer test_env.deinit();

    try test_env.assertNoErrors();
}

test "rigid tail - a result without the source's rigid tail is rejected" {
    // The callback may fail with any tag its caller chose; this result
    // lists only two.
    const src =
        \\save : (I64 -> Try({}, [DbErr(Str), ..others])) -> Try({}, [NotFound, DbErr(Str)])
        \\save = |step| {
        \\    step(1)?
        \\    Err(NotFound)
        \\}
    ;

    var test_env = try TestEnv.init("Test", src);
    defer test_env.deinit();

    try test_env.assertOneTypeError("Type Mismatch");
}

test "rigid tail - two callbacks with different rigid tails cannot both compose" {
    const src =
        \\save : (I64 -> Try({}, [A, ..first])), (I64 -> Try({}, [B, ..second])) -> Try({}, [A, B, ..first])
        \\save = |one, two| {
        \\    one(1)?
        \\    two(2)
        \\}
    ;

    var test_env = try TestEnv.init("Test", src);
    defer test_env.deinit();

    try test_env.assertOneTypeError("Type Mismatch");
}
