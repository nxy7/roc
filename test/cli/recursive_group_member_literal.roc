# A member of a recursive binding group reads another member at that member's
# own type, so a numeral one member passes to another member's parameter has
# that parameter's type: `again`'s type shows it, and the type of the member
# that holds it doesn't. Quantified with the group, the numeral's type would be
# a variable of that member's scheme which no use of the member determines, and
# converting the numeral fails at run time. The group's boundary judges it by
# the holding member's type instead, as that member's boundary of its own
# would, and defaults it, so `again` takes a `Dec`.

# The numeral in a closure inside the member.
wrap = |input| {
	k = || again(input, 0)
	k()
}

again = |input, extra| {
	_ = wrap
	_ = extra + extra
	input
}

expect wrap(5.U64) == 5

# The numeral in a closure a record inside the member holds.
make = |input| {
	held = { run: || step(input, 1) }
	(held.run)()
}

step = |input, extra| {
	_ = make
	_ = extra * extra
	input
}

expect make("a") == "a"

# The numeral in the member's own body.
holder = |input| other(input, 2)

other = |input, extra| {
	_ = holder
	_ = extra - extra
	input
}

expect holder(5.U8) == 5

# The other member first.
twice = |input, extra| {
	_ = once
	_ = extra + extra
	input
}

once = |input| twice(input, 3)

expect once(7.I64) == 7
