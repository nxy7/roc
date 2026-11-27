app [main] { pf: platform "./platform/main.roc" }

import pf.Simple

# A platform requirement types `main`, so `main` is a weak value: one value,
# never generalized, whose type keeps the variables nothing fixes. The
# platform's Model is the record `init` returns: the type of the items of
# `seen` and the payload of `mark.tag`'s `Just` are such variables. Each read
# of a polymorphic constant at them (`empty` and `blank`, directly in `main`
# and in the functions it holds) is the constant's instance where those
# variables are decided, since nothing passes `main` an instance: neither the
# platform's reads of it nor its own.

empty = []

blank = { tag: Nothing, n: 7.I64 }

starting = |mark| |{}| { value: 0.I64, seen: empty, mark }

main = {
    init: starting(blank),
    update: |m, delta| { value: m.value + delta, seen: m.seen.concat(empty), mark: if m.mark.n == 7 m.mark else blank },
    read: |m| {
        hint =
            match m.mark.tag {
                Nothing => 0
                Just(_) => 1
            }
        m.value + m.seen.len().to_i64_wrap() + m.mark.n - 7 + hint
    },
    render: |_m| Simple.leaf("hello"),
}
