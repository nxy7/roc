## `from` is a U64, so `5.I64 + from` is a type error, and `bad` binds
## nothing. The closure `tick` captures `bad`, inside the closure `go` hands
## to `run`. Nothing calls `go`, but `roc test` with test units lowers it
## anyway. It reports the type error and runs the expect beside it.
Unreached := [].{
	run : (U64 -> U64) -> U64
	run = |apply| apply(3)

	go : {} -> U64
	go = |{}| Unreached.run(|from| {
		bad = 5.I64 + from
		tick = || bad
		tick()
	})
}

expect 1 + 1 == 2
