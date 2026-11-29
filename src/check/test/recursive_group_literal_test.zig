//! In a recursive binding group, a member reads another member at that
//! member's own type, not at an instance of it, so a numeral one member passes
//! to another member's parameter has that parameter's type. The group
//! generalizes as one, but whether a literal is ambiguous is judged by the type
//! of the member whose body holds it: a numeral that member's type does not
//! show is defaulted at the group's boundary, even when another member's type
//! shows it. Quantified instead, it would be a variable of the first member's
//! scheme that no use of that member determines.

const TestEnv = @import("TestEnv.zig");

test "a numeral a constant's closure passes to another member of its recursive group is defaulted" {
    var env = try TestEnv.init("Test",
        \\holder = { run: |input| again(input, 0) }
        \\
        \\again = |input, extra| {
        \\    _ = holder
        \\    _ = extra + extra
        \\    input
        \\}
    );
    defer env.deinit();
    try env.assertDefType("again", "a, Dec -> a");
}

test "a numeral a constant's closure passes to another member of its recursive group is defaulted, the member first" {
    var env = try TestEnv.init("Test",
        \\again = |input, extra| {
        \\    _ = holder
        \\    _ = extra + extra
        \\    input
        \\}
        \\
        \\holder = { run: |input| again(input, 0) }
    );
    defer env.deinit();
    try env.assertDefType("again", "a, Dec -> a");
}

test "a numeral a closure in a function passes to another member of its recursive group is defaulted" {
    var env = try TestEnv.init("Test",
        \\wrap = |input| {
        \\    k = || again(input, 0)
        \\    k()
        \\}
        \\
        \\again = |input, extra| {
        \\    _ = wrap
        \\    _ = extra + extra
        \\    input
        \\}
    );
    defer env.deinit();
    try env.assertDefType("wrap", "a -> a");
    try env.assertDefType("again", "a, Dec -> a");
}

test "a numeral a function passes to another member of its recursive group is defaulted" {
    var env = try TestEnv.init("Test",
        \\holder = |input| again(input, 0)
        \\
        \\again = |input, extra| {
        \\    _ = holder
        \\    _ = extra + extra
        \\    input
        \\}
    );
    defer env.deinit();
    try env.assertDefType("holder", "a -> a");
    try env.assertDefType("again", "a, Dec -> a");
}

test "a numeral a nested lambda in a recursive group passes to its member's parameter stays generic" {
    var env = try TestEnv.init("Test",
        \\v = |f, n| {
        \\    k = || f(1)
        \\    if done(n) k() else v(f, n - 1)
        \\}
        \\
        \\done = |n| {
        \\    _ = v
        \\    n == 0
        \\}
        \\
        \\small : (U8 -> Str) -> Str
        \\small = |g| v(g, 3)
        \\
        \\large : (U16 -> Str) -> Str
        \\large = |g| v(g, 3)
    );
    defer env.deinit();
    try env.assertNoErrors();
}
