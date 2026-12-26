//! A `?` source row whose tail is an annotation's rigid row variable, in a
//! lambda without an annotation of its own (design.md "Try Return-Row
//! Composition").
//!
//! A callback parameter annotated `I64 -> Try({}, [DbErr(Str), ..others])` can
//! fail with DbErr and with whatever tags the caller chose for `..others`. A
//! `?` on it inside an unannotated lambda, a database transaction's body say,
//! composes into the lambda's result beside the lambda's own tags, and the
//! rigid becomes that result's tail. A result that cannot carry the rigid is
//! still rejected. `issue_14009_test.zig` covers the annotated function.

const TestEnv = @import("./TestEnv.zig");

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

test "rigid tail - the callback's call as an unannotated lambda's value composes beside a ? of the lambda's own" {
    const src =
        \\lookup : I64 -> Try(I64, [NotFound])
        \\lookup = |n| if n == 0 Err(NotFound) else Ok(n)
        \\
        \\transaction : ({} -> Try(a, [DbErr(Str), ..others])) -> Try(a, [DbErr(Str), ..others])
        \\transaction = |body| body({})
        \\
        \\save : I64, (I64 -> Try({}, [DbErr(Str), ..others])) -> Try({}, [NotFound, DbErr(Str), ..others])
        \\save = |n, step|
        \\    transaction(|{}| {
        \\        found = lookup(n)?
        \\        step(found)
        \\    })
    ;

    var test_env = try TestEnv.init("Test", src);
    defer test_env.deinit();

    try test_env.assertNoErrors();
}

test "rigid tail - an unannotated lambda's result that the function's own result cannot hold is rejected" {
    // The callback may fail with any tag its caller chose; the function's
    // result lists only two.
    const src =
        \\transaction : ({} -> Try(a, [DbErr(Str), ..others])) -> Try(a, [DbErr(Str), ..others])
        \\transaction = |body| body({})
        \\
        \\save : (I64 -> Try({}, [DbErr(Str), ..others])) -> Try({}, [NotFound, DbErr(Str)])
        \\save = |step|
        \\    transaction(|{}| {
        \\        step(1)?
        \\        Err(NotFound)
        \\    })
    ;

    var test_env = try TestEnv.init("Test", src);
    defer test_env.deinit();

    try test_env.assertOneTypeError("Type Mismatch");
}

test "rigid tail - two callbacks with different rigid tails cannot both compose into an unannotated lambda" {
    const src =
        \\transaction : ({} -> Try(a, e)) -> Try(a, e)
        \\transaction = |body| body({})
        \\
        \\save : (I64 -> Try({}, [A, ..first])), (I64 -> Try({}, [B, ..second])) -> Try({}, [A, B, ..first])
        \\save = |one, two|
        \\    transaction(|{}| {
        \\        one(1)?
        \\        two(2)?
        \\        Ok({})
        \\    })
    ;

    var test_env = try TestEnv.init("Test", src);
    defer test_env.deinit();

    try test_env.assertOneTypeError("Type Mismatch");
}
