# A callback whose error row ends in the annotation's rigid `..others`, used
# with `?` inside an unannotated lambda given to a generic function, beside an
# error of the function's own (design.md "Try Return-Row Composition"). Each
# error comes out under its own tag, the caller's own tag (JobErr) included.
RigidTailTryComposition := {}

lookup : I64 -> Try(I64, [NotFound])
lookup = |n| if n == 0 Err(NotFound) else Ok(n)

transaction : ({} -> Try(a, [DbErr(Str), ..others])) -> Try(a, [DbErr(Str), ..others])
transaction = |body| body({})

save : I64, (I64 -> Try({}, [DbErr(Str), ..others])) -> Try({}, [NotFound, DbErr(Str), ..others])
save = |n, step|
    transaction(|{}| {
        found = lookup(n)?
        step(found)?
        Ok({})
    })

save_tail : I64, (I64 -> Try({}, [DbErr(Str), ..others])) -> Try({}, [NotFound, DbErr(Str), ..others])
save_tail = |n, step|
    transaction(|{}| {
        found = lookup(n)?
        step(found)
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
