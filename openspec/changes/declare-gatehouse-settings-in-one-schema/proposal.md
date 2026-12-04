## Why

A gate's verdict depends on settings nobody can list. Read on `server/main`
at `56e74905a` (design.md, Grounding):

- **Sections are not validated.** `Gatehouse.Config.validate/1` checks only
  the 43 top-level key names (`packages/gatehouse/lib/gatehouse/config.ex:12-55`).
  A typo inside `heavy:` or `tests:` is ignored. While an extension named
  under `extensions:` is not loaded, even the top-level keys pass
  unchecked (`packages/gatehouse/lib/gatehouse/config.ex:414-419`). The file is evaluated again on every
  `Config.get/3` call.
- **About 80 environment variables switch behaviour.** A grep of
  `packages/gatehouse*`, `packages/lagrange_loop/lib`, `ops/lib` and
  `mix.exs` finds 82 distinct `GATEHOUSE_*` and `LAGRANGE_*` names. None is
  declared, none appears in a run header or a verdict row, and the
  package-surface rule exempts the whole gate package from "read the
  environment in the Config module only" (`./.gatehouse.exs:136-137`).
  Rule-relevant ones (`GATEHOUSE_ACTOR`, `GATEHOUSE_BASE`,
  `GATEHOUSE_LOCAL_ONLY`, `GATEHOUSE_KEEP_GOING`, `GATEHOUSE_IN_HOOK`)
  change an outcome with nothing on record (rules review F14).
- **Hooks parse the config with `sed`.** `pre-commit` takes `base:` with a
  regex (`packages/gatehouse/priv/githooks/pre-commit:21`), so a computed
  base such as RESHER's `base: System.get_env("RESHER_BASE_REF", "main")`
  is read as `main`. `commit-msg-text` greps for `cyrillic: :forbid`
  (`commit-msg-text:13`).
- **One concept, two sections; non-gate keys at the top.** `heavy` and
  `heavy_run` both configure heavy runs (`./.gatehouse.exs:225-227`).
  `prices`, `prices_as_of` and `sessions` are session accounting keys at
  the top level of a gate file.
- **Machine facts live in the repository.** `handback: [host:
  "dev1@130.17.17.61", ...]` (`./.gatehouse.exs:207`), the Mac seat name
  computed from `:os.type()` (`./.gatehouse.exs:232`) and `consumer_roots:
  ["../axonn-elixir", "../reelsberry", "../resher"]` (`./.gatehouse.exs:468`).
  A second developer or host needs a repository edit (gates review F9,
  rules review F11).

## What Changes

- **Each section is validated by the schema its module owns
  (`gates/FR-036`).** A section's keys, types, defaults and docs are one
  declaration in the module that reads the section. A wrong nested key or
  type fails the read naming the key path and the known keys. The keys
  of an extension that is not loaded are listed as unvalidated, never
  passed in silence.
- **One table of environment overrides (`gates/FR-037`).** Every
  variable the platform reads is a row: name, the setting it overrides or
  the signal it carries, type, doc, and `set_by:` (`:any` or `:person`).
  A read of an undeclared name fails. The gate package loses its
  `os_env_exempt` line. The refusal of a `:person` variable to an agent or
  runner actor is not here: it belongs to `know-who-drives-the-loop`.
- **`mix gatehouse.config [KEY] [--explain]` (`gates/FR-038`).** It prints
  the resolved value and its source (default, `.gatehouse.exs`, seat file
  or `env NAME`); `--explain` adds the type, the default, the doc, the
  variable and who may set it.
- **The resolved settings in one JSON file (`gates/FR-039`).**
  `mix gatehouse.config --write` writes `<git-common-dir>/gatehouse/config.json`
  with the digests of its sources, so a hook reads a resolved value and
  can tell a stale file.
- **Non-default settings are on record (`gates/FR-040`).** The run
  header prints them and the verdict and ledger rows carry their
  fingerprint.
- **One section per concept (`gates/FR-041`).** `heavy_run` merges into
  `heavy`. `sessions`, `prices` and `prices_as_of` move under the
  validated section of the extension whose package reads them. An old key
  fails naming its new path.
- **Per-machine facts in a seat file (`gates/FR-042`).**
  `~/.config/lagrange/seat.exs` holds `host`, `seat`, `handback` and
  `consumer_roots`, written by `mix gatehouse.seat.install`. A repository
  value for one of these keys fails naming the seat file. The default
  remote and the seat port are one setting each.

Deleted: the top-level `heavy_run`, `sessions`, `prices` and
`prices_as_of` keys; the `os_env_exempt` entry for
`packages/gatehouse/lib/**/*.ex`; the `handback: [host:, path:]`, the
`heavy: [seat:]` expression and `consumer_roots:` in Lagrange's
`.gatehouse.exs`; the hard-coded `"server"` remote default in the five
places that repeat it, and the second definition of the seat port
`47_047` in `packages/gatehouse/priv/mix/gate_slot.exs`.

## Non-Goals

- Refusing a variable to an agent or runner actor. This change marks each
  row `set_by:`; `know-who-drives-the-loop` refuses by actor.
- The check kernel's own option schemas. A check validates its options
  through the schema `rebuild-the-gates-on-one-check-kernel` defines; this
  change validates the sections around it.
- The hooks that read `config.json`. `install-git-hooks-from-gatehouse-only`
  changes them.
- The verdict store. `record-one-verdict-per-tree` keys verdicts on the
  fingerprint this change defines.
- The `shell: [account_names:]` defaults. `drop-the-axonn-defaults-from-the-shell`
  removes them; this change moves no account name.
- The host's Ansible inventory and profile (`give-the-host-facts-one-home`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: ADDED `gates/FR-036` to `gates/FR-042`.

## Impact

- `packages/gatehouse`: `Gatehouse.Config` (schemas, the cached read, the
  override table, the seat file), `Gatehouse.Config.Section` (a schema
  callback), `Mix.Tasks.Gatehouse.Config` (new), `Gatehouse.Seat` and
  `Mix.Tasks.Gatehouse.Seat.Install`, the run header in `Gatehouse.Gates`,
  the ledger row and `Gatehouse.Verdicts` row, `Gatehouse.HeavyRun`,
  `Gatehouse.Handback`, `Gatehouse.HeavyRun.Remote`.
- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec` (its section gains
  `sessions`, `prices`, `prices_as_of` and drops `consumer_roots`),
  `Gatehouse.OpenSpec.Sessions`, `Gatehouse.OpenSpec.LanePush`.
- `packages/lagrange_loop`: `Lagrange.Loop.Config` declares its section's
  schema and its variables in the table.
- Lagrange's `.gatehouse.exs`: the moved keys.
- No resource, attribute or migration.

## Consumers

- RESHER: `.gatehouse.exs` computes `base:` from `RESHER_BASE_REF` and
  holds `loop:` with its staging deploy; today the hooks read neither.
  Cost: a typo in a section now fails the read; the variables it reads
  through the platform must be rows of the table.
  Escape hatch: a product keeps any key of its own under its own
  extension's section, validated by its own schema.
- Axonn, Reelsberry: `.gatehouse.exs` sections are validated on the next
  pin bump; a renamed key fails naming its new path.
  Cost: one edit per renamed key.
  Escape hatch: `mix gatehouse.config --explain KEY` names the new path.

## Depends on

`fold-the-gate-changes-and-enforce-the-stated-rules`: it lands the supersede
notes and the "no new mechanism beside an old one" rule this change is
checked against.

Related, not superseded: `drop-the-axonn-defaults-from-the-shell` (account
names), and task 2.2 of `close-the-ratchet-and-surface-follow-ups` (env
reads of other packages, moved into their Config modules; this change
builds on it and covers the gate package).
