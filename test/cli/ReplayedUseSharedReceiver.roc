ReplayedUseSharedReceiver := {}

# Four uses of one function whose where clause chains two methods:
# `a.encode` gives a value whose own `out` method makes the result
# (design.md "Whole-use replay"). The first use makes `show` replayable and
# the second settles as the source of its shape. The last two pass the same
# record field, so their `a.encode` relations wait on one receiver and reach
# the drain as one entry. The first of them replays the source's instance,
# and its relation in that entry is skipped; the other use's settles.

Shown := [Shown(Str)].{
	out : Shown -> Str
	out = |Shown.Shown(s)| s
}

Fmt := [Fmt].{
	encode_str : Fmt, Str -> Try(Shown, [])
	encode_str = |_, s| Ok(Shown.Shown("<${s}>"))
}

show : a -> Str where [a.encode : a, Fmt -> Try(given, []), given.out : given -> Str]
show = |value|
	match value.encode(Fmt.Fmt) {
		Ok(given) => given.out()
	}

view : { r : { a : Str, b : Str, c : Str } } -> Str
view = |{ r }| {
	a = show(r.a)
	b = show(r.b)
	c1 = show(r.c)
	c2 = show(r.c)
	"${a} ${b} ${c1} ${c2}"
}

expect view({ r: { a: "1", b: "2", c: "3" } }) == "<1> <2> <3> <3>"

expect view({ r: { a: "", b: "x", c: "y z" } }) == "<> <x> <y z> <y z>"
