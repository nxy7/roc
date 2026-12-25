X := { a : List(Undef) ?? [], b : U64 }

main! = |_| {
	x : X
	x = { b: 1 }
	echo!(x.b.to_str())
	Ok({})
}
