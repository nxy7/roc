# A nominal whose omitted field defaults to a closure, for Main.roc to
# construct from another module.
Labels := { name : Str, suffix : (() -> Str) ?? (|| "?") }
