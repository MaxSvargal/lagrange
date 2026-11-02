## Context

Six defects from the two ports, each closed by its own test. They go into a first deploy, so
none of them adds a variable or changes a secret, and no new doctor failure fires on a value the
hosts' generator `openssl rand -base64 32 | tr -d '\n'` produces.

## Decisions

### The project resource says which product shape this is

A host product and a standalone product differ in the resource they configure as
`Lagrange.Assets.Asset`'s `:project_resource`. Axonn names `Lagrange.Hosting.Project`, Reelsberry
names `Lagrange.Platform.Standalone.Project`, and the fallback when neither is set is the standalone
one, as it is in the asset resource itself. Whether `lagrange_hosting` is loaded would not separate
them: a standalone product can have the package on its path through a dependency.

### Read the named function's body, and read it narrowly

A function alias can be read soundly when the check holds to one form: the alias names a local
function by capture, directly or in a list, and that function's body calls `Mix.Task.run` or
`Mix.Task.rerun` with a literal `"--no-start"` in the argument list. This is the same strength as
the text check it sits beside, which already trusts a string in `mix.exs` to reach `mix test`.

A remote capture, a flag computed at runtime, a call through another function and `System.cmd` stay
findings. Each of those errs towards a finding, which a product can record under `departures`. A
second declaration was not added, since that is one more fact for a product to keep true.

### The upgrader asks the wiring check

`test_alias` returned a refusal for any function alias. It now calls `Wiring.no_start?/1` first, so
the check and the upgrader cannot disagree. A function alias without the flag is still refused,
because the upgrader will not rewrite a function's body.

### Blank is unset

`String.trim/1` decides, in the one place `Runtime` reads a variable. A variable with a `parse`
never sees a blank value, so a parser needs no case for it.

### The doctor calls the boot's own check

The boot's rule lives in `AshSandbox.EncryptedSecret.warm/0`: no key is a no-op, and a key that does
not decode to 32 bytes raises `ArgumentError` with a message holding only the length or the fact it
is not Base64. The check calls that function and adds the command that fixes it, so the rule has one
home and no value reaches the output. A generator test runs the real `openssl` command.

It lives in `lagrange_model_access`, which owns the `ash_sandbox` dependency. Both products register
that extension. A product that leaves the extension out gets no check, and it also does not use the
sandbox through the platform.

### `Payments` stops taking the argument

No production caller passes an identity; every one calls with no argument, and a test in Axonn is
the only direct call with one. Reading the identity from the argument and the provider from the
product could only answer from two products, so both now come from the running product. A
single-product release gets the same answer, and `billing/FR-030/S1/release-currency-unchanged`
holds that.

`Billing.currency/1` keeps its argument: its callers hold an identity for other reasons.

### Delete `move_payments`

Mix compiles the project when it cannot find a dependency's task, and a definition holding
`identity do payments(...)` fails that compile with an unknown-option error, so the step cannot run
in a real product. Axonn already declares `billing do payments(...)` and Reelsberry has no payments,
so nothing on the current upgrade path needs it. Making it work would mean parsing a product source
before Mix can load the upgrader, for no product.
