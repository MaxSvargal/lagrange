## Why

The agents-help audit of 2026-12-19 (`~/manual/review-1219/agents-help.md`, proposals 1, 6, 7 and 8) measured where loop and lane sessions lose their work to the environment rather than to the task:

- 462 tool results in 305 loop sessions read "could not compile dependency", :phoenix 196 of them: Phoenix's `compile` alias `File.cp!`s `installer/templates/phx_web/components/core_components.ex.eex` into `deps/phoenix/priv/templates/phx.gen.live/` (`deps/phoenix/mix.exs:300-307`) and sets the copy's mode and times, which only its owner may do. A turn as a pool account (`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:46`) meets the copy another account made and fails "not owner".
- 171 of 1,349 `mix lagrange.focus` calls failed on the database, 51 "the docker daemon is not responding": the local run (`packages/lagrange_loop/lib/lagrange/loop/focused_tests.ex`) starts `mix test` with no container engine to run.
- 1,112 results in 631 sessions open with "Ecto.Migration.Runner.end_command/0 is undefined" from `packages/visitor_sign_in/lib/visitor_sign_in/store/ecto.ex:126`, guarded on `Ecto.Migration`, which an umbrella compile has loaded while `ecto_sql` (`only: :test`) is off the package's code path.
- `mix gatehouse.openspec.task CHANGE ID --record`, a text check, ran 1,200 times; Mix compiled every dependency before finding the task, and 81 runs failed on that compile.
- 8 of 8 `Skill lagrange-lane-protocol` calls in Lagrange slots failed "Unknown skill": a slot has no `.claude/skills` and the coder runs `--setting-sources project`.

## What Changes

- **A turn owns Phoenix's template target (`coding-loop/FR-10457`).** Before the CLI starts, the as-user script replaces `deps/phoenix/priv/templates/phx.gen.live/core_components.ex.eex`, when another account owns it, with its own copy through the group-writable directory, and names a file it cannot replace.
- **A focused run with no container engine goes to a seat (`coding-loop/FR-10458`).** Where the run would go local, `lagrange-lane-run` is on `PATH` and `docker info` fails, `mix lagrange.focus` runs `lagrange-lane-run REPO files:PATHS --wait 1800`, prints that it did, and ends with its exit.
- **The Ecto store's migration compiles only beside its runner (`accounts/FR-103`).**
- **The task check compiles nothing on a built checkout (`testing/FR-12193`).** `Gatehouse.StepAlias` gains `gatehouse.openspec.task`, which loads the build in place as the commit guards do (`testing/FR-9166`).
- **A switched slot links the platform's skills (`coding-loop/FR-10459`).** `Slot.switch/4` links each skill of `gatehouse_openspec`'s Claude plugin into `.claude/skills/` where the slot has none of that name and lists the links in the repository's `info/exclude`.

## Non-Goals

- A per-account `deps/phoenix` copy, and the slot preparation proving `mix compile` as each pool account: the first doubles a 135-directory tree per account, the second needs the runner to start a compile as every pool account on each take; both wait for a measured residue after this change.
- Package test configs of a product reaching a socket `PGHOST` (`dated_records` and the package template): they live in the product's repository.

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-10457`, `coding-loop/FR-10458`, `coding-loop/FR-10459` (added).
- `testing`: `testing/FR-12193` (added).
- `accounts`: `accounts/FR-103` (added).

## Impact

`lagrange_loop` (`agent/cli.ex`, `focused_tests.ex`, `slot.ex`), `gatehouse` (`priv/mix/step_alias.exs`), `visitor_sign_in` (`store/ecto.ex`). A loop host takes the new turn script and slot switch at its next pin raise.
