## Unreached.roc's `go`, called by an expect, so every `roc test` lowers it.
## `roc test` reports the type error, and the expect crashes where it calls
## the rejected code.
Reached := [].{
	run : (U64 -> U64) -> U64
	run = |apply| apply(3)

	go : {} -> U64
	go = |{}| Reached.run(|from| {
		bad = 5.I64 + from
		tick = || bad
		later = || tick()
		later()
	})
}

expect Reached.go({}) == 8
