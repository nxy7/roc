//! Whole-use replay (design.md "Whole-use replay") with two uses that pass
//! one receiver.
//!
//! `show`'s where clause chains two methods: `a.encode` gives a value whose
//! own `out` method makes the result. In `view`, `r.a`'s use makes `show`
//! replayable and `r.b`'s settles as the source of its shape. The last two
//! uses pass the same field, so their `a.encode` relations wait on one
//! receiver and reach the drain as one deferred entry. The first of them
//! replays the source's settled instance, so its relations are skipped, the
//! one in that shared entry included; the other use's relation in the entry
//! still settles. When the replayed use's relation was processed with the
//! entry, the requirement it derived (`Fmt.encode_str`) was skipped as the
//! replayed use's own, and its result, which `out` is called on, never
//! resolved.
const std = @import("std");
const TestEnv = @import("TestEnv.zig");

fn replayedUses(env: *const TestEnv) usize {
    var count: usize = 0;
    for (env.checker.use_instances.items) |use| {
        if (use.state == .replayed) count += 1;
    }
    return count;
}

const show_source =
    \\Shown := [Shown(Str)].{
    \\  out : Shown -> Str
    \\  out = |Shown.Shown(s)| s
    \\}
    \\
    \\Fmt := [Fmt].{
    \\  encode_str : Fmt, Str -> Try(Shown, [])
    \\  encode_str = |_, s| Ok(Shown.Shown(s))
    \\}
    \\
    \\show : a -> Str where [a.encode : a, Fmt -> Try(given, []), given.out : given -> Str]
    \\show = |value|
    \\  match value.encode(Fmt.Fmt) {
    \\    Ok(given) => given.out()
    \\  }
    \\
;

const view_source =
    \\view : { r : { a : Str, b : Str, c : Str } } -> Str
    \\view = |{ r }| {
    \\  a = show(r.a)
    \\  b = show(r.b)
    \\  c1 = show(r.c)
    \\  c2 = show(r.c)
    \\  "${a} ${b} ${c1} ${c2}"
    \\}
;

test "a replayed use's relation in an entry shared with another use's is skipped" {
    var env = try TestEnv.init("Test", show_source ++ "\n" ++ view_source);
    defer env.deinit();
    try env.assertNoErrors();
    try env.assertDefType("view", "{ r: { a: Str, b: Str, c: Str } } -> Str");
    // The third use replays the second's instance; the fourth shares an
    // entry with it, so it settles its own.
    try std.testing.expectEqual(@as(usize, 1), replayedUses(&env));
}

test "a replayed use of an imported scheme in an entry shared with another use's is skipped" {
    const library =
        \\Lib := [L].{
        \\  Shown := [Shown(Str)].{
        \\    out : Lib.Shown -> Str
        \\    out = |Shown(s)| s
        \\  }
        \\
        \\  Fmt := [Fmt].{
        \\    encode_str : Lib.Fmt, Str -> Try(Lib.Shown, [])
        \\    encode_str = |_, s| Ok(Shown(s))
        \\  }
        \\
        \\  show : a -> Str where [a.encode : a, Lib.Fmt -> Try(given, []), given.out : given -> Str]
        \\  show = |value|
        \\    match value.encode(Fmt) {
        \\      Ok(given) => given.out()
        \\    }
        \\}
    ;
    var library_env = try TestEnv.init("Lib", library);
    defer library_env.deinit();
    try library_env.assertNoErrors();

    const source =
        \\import Lib
        \\
        \\view : { r : { a : Str, b : Str, c : Str } } -> Str
        \\view = |{ r }| {
        \\  a = Lib.show(r.a)
        \\  b = Lib.show(r.b)
        \\  c1 = Lib.show(r.c)
        \\  c2 = Lib.show(r.c)
        \\  "${a} ${b} ${c1} ${c2}"
        \\}
    ;
    var env = try TestEnv.initWithImport("Main", source, "Lib", &library_env);
    defer env.deinit();
    try env.assertNoErrors();
    try env.assertDefType("view", "{ r: { a: Str, b: Str, c: Str } } -> Str");
    try std.testing.expectEqual(@as(usize, 1), replayedUses(&env));
}

test "uses that share a receiver with no source to replay each settle their own" {
    // Without `r.b`'s use there is no source of the shape when the shared
    // entry is processed: the third use settles as the source, and nothing
    // is replayed.
    const source = show_source ++
        \\
        \\view : { r : { a : Str, c : Str } } -> Str
        \\view = |{ r }| {
        \\  a = show(r.a)
        \\  c1 = show(r.c)
        \\  c2 = show(r.c)
        \\  "${a} ${c1} ${c2}"
        \\}
    ;
    var env = try TestEnv.init("Test", source);
    defer env.deinit();
    try env.assertNoErrors();
    try env.assertDefType("view", "{ r: { a: Str, c: Str } } -> Str");
    try std.testing.expectEqual(@as(usize, 0), replayedUses(&env));
}
