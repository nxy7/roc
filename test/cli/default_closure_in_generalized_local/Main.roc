# A construction that omits a field whose default is a closure, inside a
# local function that stays one (it captures `s`) and is generalized (its
# argument is unused): with specialization the construction is lowered in the
# local function's own evidence scope. The default is a closed expression
# whose closure was checked at the root scope, of this module (`Opts`) and of
# another (`Labels`).
import Labels

Opts := { name : Str, extra : (() -> Str) ?? (|| "!") }

shout : Str -> Str
shout = |s| {
	wrap = |_| {
		opts : Opts
		opts = { name: s }
		Str.concat(opts.name, (opts.extra)())
	}
	wrap({})
}

ask : Str -> Str
ask = |s| {
	wrap = |_| {
		label : Labels
		label = { name: s }
		Str.concat(label.name, (label.suffix)())
	}
	wrap({})
}

expect shout("a") == "a!"
expect ask("b") == "b?"
