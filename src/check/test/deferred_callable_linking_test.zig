//! Linking the deferred requirement callables (design.md "Deferred
//! requirement callables") of many uses whose relations share one deferred
//! entry.
//!
//! `show`'s where clause chains requirements: `a.encode` gives a value that
//! eight more methods are required of. Every use after the first defers
//! copying its callables until the drain links them. Every use here passes the
//! same field, whose type only the last expression of `view` settles, so
//! their `a.encode` relations wait on one receiver and reach the drain as one
//! entry. Linking a use appends its copied requirements to the type store's
//! constraint list, so with this many uses the list moves while the entry's
//! uses are being linked. When the entry's constraints were read through a
//! slice taken before the first link, the uses after the move were never
//! linked, and `trim` was reported as called on a value that "never resolved
//! to a concrete type".
const TestEnv = @import("TestEnv.zig");

const source =
    \\Fmt := [Fmt].{
    \\  encode_str : Fmt, Str -> Try(Str, [])
    \\  encode_str = |_, s| Ok(s)
    \\}
    \\
    \\show : a -> Str where [
    \\  a.encode : a, Fmt -> Try(given, []),
    \\  given.trim : given -> Str,
    \\  given.trim_start : given -> Str,
    \\  given.trim_end : given -> Str,
    \\  given.is_empty : given -> Bool,
    \\  given.to_utf8 : given -> List(U8),
    \\  given.count_utf8_bytes : given -> U64,
    \\  given.with_ascii_lowercased : given -> Str,
    \\  given.with_ascii_uppercased : given -> Str,
    \\]
    \\show = |value|
    \\  match value.encode(Fmt.Fmt) {
    \\    Ok(given) => given.trim()
    \\  }
    \\
    \\view = |{ c }| {
    \\  shown = [
    \\    show(c), show(c), show(c), show(c), show(c), show(c), show(c), show(c), show(c), show(c),
    \\    show(c), show(c), show(c), show(c), show(c), show(c), show(c), show(c), show(c), show(c),
    \\    show(c), show(c), show(c), show(c), show(c), show(c), show(c), show(c), show(c), show(c),
    \\    show(c), show(c), show(c), show(c), show(c), show(c), show(c), show(c), show(c), show(c),
    \\    show(c), show(c), show(c), show(c), show(c), show(c), show(c), show(c), show(c), show(c),
    \\    show(c), show(c), show(c), show(c), show(c), show(c), show(c), show(c), show(c), show(c),
    \\  ]
    \\  List.append(shown, Str.trim(c))
    \\}
;

test "every use of one deferred entry is linked while linking grows the constraint list" {
    var env = try TestEnv.init("Test", source);
    defer env.deinit();
    try env.assertNoErrors();
    try env.assertDefType("view", "{ c: Str } -> List(Str)");
}
