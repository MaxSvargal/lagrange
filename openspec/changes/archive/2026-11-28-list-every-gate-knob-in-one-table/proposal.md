## Why

The gates take their settings from two places. `.gatehouse.exs` is one table: `Gatehouse.Config` (`packages/gatehouse/lib/gatehouse/config.ex`) names its keys, refuses an unknown one, and lets an extension add a section. The environment is not: 52 `GATEHOUSE_*` variables are read in about 40 files of `packages/gatehouse*/lib`, each with its default and its parsing in the file that reads it (`GATEHOUSE_HEAP_CAP` in `capped.ex:151`, `GATEHOUSE_OVERLOAD_WAIT_MS` in `gates/overload.ex:314`). Nothing lists them, so an operator learns a knob from a doc page or the code, a misspelt one is ignored without a word, and 13 files read theirs through `System.get_env/1` past `Gatehouse.Config.env/1`, so a test cannot set them through the `:env` override.

The owner decided on 2026-11-28 that the knobs get one table and one command that shows what is in force, and not a new configuration format.

## What Changes

- `Gatehouse.Config` holds one table of the environment knobs: each `GATEHOUSE_*` name with its kind (integer, flag, text, path), its default and one line on what it changes.
- `Gatehouse.Config.env/1` reads only a name the table holds and raises naming the table for any other. Every read of a `GATEHOUSE_*` variable in `packages/gatehouse*/lib` goes through it, so the 13 direct `System.get_env/1` reads move.
- `mix gatehouse.config` prints every `.gatehouse.exs` key the project sets and every knob with the value in force and where it came from: the environment, the file or the default. `--json` prints the same as data. It writes nothing and never fails.
- A `GATEHOUSE_*` variable set in the environment that the table does not hold is named by `mix gatehouse.config` as unknown, with the nearest known name.

## Non-Goals

- A new configuration format, or moving knobs into `.gatehouse.exs`: products keep their files as they are.
- The limits written as module attributes (about 68, such as `@wait_ms 600_000` in `gates/overload.ex:27`). Each one that someone needs to tune becomes a row of this table in its own change.
- Environment variables of other packages (`LAGRANGE_*`), and the variables gatehouse sets for its children (`GATEHOUSE_HANDBACK`), which stay where they are written.

## Impact

- `packages/gatehouse/lib/gatehouse/config.ex`: the knob table and `env/1`.
- The 13 files reading `System.get_env("GATEHOUSE_…")`, among them `actor.ex`, `base.ex`, `budget.ex`, `capped.ex`, `ceiling.ex`, `mutation/catch.ex`, `step_key.ex`, `tests/closure.ex`, `tests/lanes.ex`, `tests/recorder.ex` and `tests/watch.ex`.
- New `packages/gatehouse/lib/mix/tasks/gatehouse.config.ex` and its test; `api.snapshot`.
- `docs/agents/gates.md`: one line pointing to `mix gatehouse.config`.

## Consumers

- RESHER: `.gatehouse.exs` runs the gates; its CI and loop hosts set `GATEHOUSE_*` variables, which read as before.
  Cost: none, unless a host sets a misspelt name, which `mix gatehouse.config` now names.
  Escape hatch: none needed; nothing is refused at run time.
- Axonn: as RESHER.
  Cost: none.
  Escape hatch: none needed.
