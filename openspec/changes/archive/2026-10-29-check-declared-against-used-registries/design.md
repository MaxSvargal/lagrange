## Decisions

- **One mechanism.** `Gatehouse.Registries` takes adapters implementing
  `declared/1` and `used/1`, each returning `%{key => [location]}`. The
  diff, the baseline and the message format are shared.
- **Static reads.** Adapters read source and config with
  `Code.string_to_quoted/2` and `Config.Reader`, so they run without
  booting an app; a computed key (`Application.get_env(app, var)`) is
  reported as `dynamic` once, by location, never guessed.
- **Queues by extension.** The queue owner comes from each extension's
  config section, so a worker in a package may use only its own
  extension's queues or the kernel's.

## Edge cases

| case | handling |
|---|---|
| a config key read only in a product | declared in the package, used in the product: the canary run adds the product's reads; without it, reported unverified |
| an env var read with a default | still a read; must be in the template |
| an env var only CI sets (`LAGRANGE_TEST_*`) | declared in `.gatehouse.exs` `ci_env:` |
| a test file for a module that moved | the moved module's name is compiled: passes |
| a support file under `test/support` | not a test file; not judged |

## Enforcement

Tests keyed `testing/FR-307/S1`-`S4`.
