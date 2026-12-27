# Each type has its own `is_eq` and `to_hash`, and the constants that compare its
# sets share the evidence of one site, while several workers lower them at once.
# Each must use the substitutions it recorded itself.
City := { text : Str }.{
	is_eq : City, City -> Bool
	is_eq = |a, b| a.text.with_ascii_lowercased() == b.text.with_ascii_lowercased()
	to_hash = |value, hasher| value.text.with_ascii_lowercased().to_hash(hasher)
}

Color := { text : Str }.{
	is_eq : Color, Color -> Bool
	is_eq = |a, b| a.text.with_ascii_lowercased() == b.text.with_ascii_lowercased()
	to_hash = |value, hasher| value.text.with_ascii_lowercased().to_hash(hasher)
}

Fruit := { text : Str }.{
	is_eq : Fruit, Fruit -> Bool
	is_eq = |a, b| a.text.with_ascii_lowercased() == b.text.with_ascii_lowercased()
	to_hash = |value, hasher| value.text.with_ascii_lowercased().to_hash(hasher)
}

Metal := { text : Str }.{
	is_eq : Metal, Metal -> Bool
	is_eq = |a, b| a.text.with_ascii_lowercased() == b.text.with_ascii_lowercased()
	to_hash = |value, hasher| value.text.with_ascii_lowercased().to_hash(hasher)
}

city1 = Set.from_list([City.{ text: "A1" }])
city2 = Set.from_list([City.{ text: "A2" }])
city3 = Set.from_list([City.{ text: "A3" }])
city4 = Set.from_list([City.{ text: "A4" }])
city5 = Set.from_list([City.{ text: "A5" }])
city1_same = city1 == Set.from_list([City.{ text: "a1" }])
city2_same = city2 == Set.from_list([City.{ text: "a2" }])
city3_same = city3 == Set.from_list([City.{ text: "a3" }])
city4_same = city4 == Set.from_list([City.{ text: "a4" }])
city5_same = city5 == Set.from_list([City.{ text: "a5" }])

color1 = Set.from_list([Color.{ text: "A1" }])
color2 = Set.from_list([Color.{ text: "A2" }])
color3 = Set.from_list([Color.{ text: "A3" }])
color4 = Set.from_list([Color.{ text: "A4" }])
color5 = Set.from_list([Color.{ text: "A5" }])
color1_same = color1 == Set.from_list([Color.{ text: "a1" }])
color2_same = color2 == Set.from_list([Color.{ text: "a2" }])
color3_same = color3 == Set.from_list([Color.{ text: "a3" }])
color4_same = color4 == Set.from_list([Color.{ text: "a4" }])
color5_same = color5 == Set.from_list([Color.{ text: "a5" }])

fruit1 = Set.from_list([Fruit.{ text: "A1" }])
fruit2 = Set.from_list([Fruit.{ text: "A2" }])
fruit3 = Set.from_list([Fruit.{ text: "A3" }])
fruit4 = Set.from_list([Fruit.{ text: "A4" }])
fruit5 = Set.from_list([Fruit.{ text: "A5" }])
fruit1_same = fruit1 == Set.from_list([Fruit.{ text: "a1" }])
fruit2_same = fruit2 == Set.from_list([Fruit.{ text: "a2" }])
fruit3_same = fruit3 == Set.from_list([Fruit.{ text: "a3" }])
fruit4_same = fruit4 == Set.from_list([Fruit.{ text: "a4" }])
fruit5_same = fruit5 == Set.from_list([Fruit.{ text: "a5" }])

metal1 = Set.from_list([Metal.{ text: "A1" }])
metal2 = Set.from_list([Metal.{ text: "A2" }])
metal3 = Set.from_list([Metal.{ text: "A3" }])
metal4 = Set.from_list([Metal.{ text: "A4" }])
metal5 = Set.from_list([Metal.{ text: "A5" }])
metal1_same = metal1 == Set.from_list([Metal.{ text: "a1" }])
metal2_same = metal2 == Set.from_list([Metal.{ text: "a2" }])
metal3_same = metal3 == Set.from_list([Metal.{ text: "a3" }])
metal4_same = metal4 == Set.from_list([Metal.{ text: "a4" }])
metal5_same = metal5 == Set.from_list([Metal.{ text: "a5" }])

main! = |_| {
	all_same = [
		city1_same,
		city2_same,
		city3_same,
		city4_same,
		city5_same,
		color1_same,
		color2_same,
		color3_same,
		color4_same,
		color5_same,
		fruit1_same,
		fruit2_same,
		fruit3_same,
		fruit4_same,
		fruit5_same,
		metal1_same,
		metal2_same,
		metal3_same,
		metal4_same,
		metal5_same,
	]
	echo!("${all_same.count_if(|same| same).to_str()} of ${all_same.len().to_str()} sets are the same\n")
	Ok({})
}
