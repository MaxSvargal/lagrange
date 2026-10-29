## Context

`check-the-product-at-boot` makes boot checks a list of functions over the
product declaration, run by `boot!/0`. The extension contract adds
`boot_checks/0` and `config_keys/0` per extension.

## Decisions

- **One list, two callers.** `boot!/0` raises on the first failure. The
  doctor runs all of them and reports each, so one run shows every problem.
- **No supervision tree.** The checks read the declaration and the app env.
  A check that needs the repo opens one connection and closes it.
- **Next step on every failure.** A failing check returns its fix text, the
  way `mix precommit` steps carry theirs.

## Reuse record

- The boot-check list and its runner.
- The `ok|warn|fail` line format of `mix host.status`.

## Enforcement

Tests keyed `platform/FR-073/S1` to `S3` over a fixture product.

## Risks / Trade-offs

- **`--env prod` reads secrets into a dev shell.** Mitigation: values are
  never printed, only key names.
