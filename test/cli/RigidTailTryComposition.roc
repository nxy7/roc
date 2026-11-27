# A callback whose error row ends in the annotation's rigid `..others`, used
# in a function whose result adds a tag of its own beside that row: a `?` on
# the callback, the callback's call as the body's value, and both inside an
# unannotated lambda given to a generic function (design.md "Try Return-Row
# Composition"). Each error comes out under its own tag, the caller's own
# tag (JobErr) included.
RigidTailTryComposition := {}

lookup : I64 -> Try(I64, [NotFound])
lookup = |n| if n == 0 Err(NotFound) else Ok(n)

save : I64, (I64 -> Try({}, [DbErr(Str), ..others])) -> Try({}, [NotFound, DbErr(Str), ..others])
save = |n, step| {
    found = lookup(n)?
    step(found)?
    Ok({})
}

save_tail : I64, (I64 -> Try({}, [DbErr(Str), ..others])) -> Try({}, [NotFound, DbErr(Str), ..others])
save_tail = |n, step| {
    found = lookup(n)?
    step(found)
}

transaction : ({} -> Try(a, [DbErr(Str), ..others])) -> Try(a, [DbErr(Str), ..others])
transaction = |body| body({})

save_in_transaction : I64, (I64 -> Try({}, [DbErr(Str), ..others])) -> Try({}, [NotFound, DbErr(Str), ..others])
save_in_transaction = |n, step|
    transaction(|{}| {
        found = lookup(n)?
        step(found)?
        Ok({})
    })

queue : I64 -> Try({}, [DbErr(Str), JobErr(Str)])
queue = |n| if n == 1 Err(DbErr("locked")) else if n == 2 Err(JobErr("full")) else Ok({})

describe : Try({}, [NotFound, DbErr(Str), JobErr(Str)]) -> Str
describe = |result|
    match result {
        Ok({}) => "ok"
        Err(NotFound) => "not found"
        Err(DbErr(why)) => "db: ${why}"
        Err(JobErr(why)) => "job: ${why}"
    }

expect describe(save(0, queue)) == "not found"
expect describe(save(1, queue)) == "db: locked"
expect describe(save(2, queue)) == "job: full"
expect describe(save(3, queue)) == "ok"
expect describe(save_tail(0, queue)) == "not found"
expect describe(save_tail(1, queue)) == "db: locked"
expect describe(save_tail(2, queue)) == "job: full"
expect describe(save_tail(3, queue)) == "ok"
expect describe(save_in_transaction(0, queue)) == "not found"
expect describe(save_in_transaction(1, queue)) == "db: locked"
expect describe(save_in_transaction(2, queue)) == "job: full"
expect describe(save_in_transaction(3, queue)) == "ok"
