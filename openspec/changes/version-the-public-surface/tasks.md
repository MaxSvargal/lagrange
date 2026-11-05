## 1. Rows

- [x] 1.1 Write event and task rows, tag product-facing tasks, and regenerate snapshots; verify `platform/FR-099/S1` and `S2`; oracle: an existing `events/0` entry removed fails the gate.
  Fault-injection: packages/gatehouse/lib/gatehouse/package_surface/api.ex -- made the interpreted `events/0` list empty in `declared/2`
  Caught-by: packages/gatehouse/test/gatehouse/api_events_test.exs -- "a package that stops declaring an event fails, naming it"
  Oracle: removing `[:lagrange, :engine, :reconciled]` from `Lagrange.Engine.Telemetry.events/0` made `mix gatehouse.api` fail naming it.

## 2. Impact

- [x] 2.1 Add `covers:` to the upgrade step and fill it for existing upgraders; verify a test reading them.
  Fault-injection: packages/gatehouse/lib/gatehouse/package_surface/api.ex -- dropped `covered(package_root)` from the window's allowed rows
  Caught-by: packages/gatehouse/test/gatehouse/api_window_test.exs -- "a row an upgrader covers may go"
  Reading the real upgraders: ops/test/upgrader_covers_test.exs.
- [ ] 2.2 Add `--dry-run`; verify `platform/FR-100/S1`; oracle: on Reelsberry from a real earlier pin, the listed rows match what the last upgrade changed.

## 3. Wildcard

- [x] 3.1 Write `packages/gatehouse/test/gatehouse/package_surface/api_wildcard_test.exs` for `platform/FR-156/S1` and `S2` first over a git fixture; verify red on S1 against `flip?/3` in `packages/gatehouse/lib/gatehouse/package_surface/api.ex:139-144`.
- [x] 3.2 Make the `<package>/*` entry cover the set its adding commit dropped, by D5; verify S1 and S2 and `mix gatehouse.api` on this tree; oracle: matching the entry by text alone, as today, passes R3 in S1.
  Fault-injection: packages/gatehouse/lib/gatehouse/package_surface/api.ex -- the old text-only `flip?` check (every dropped row passes while the entry is present)
  Caught-by: packages/gatehouse/test/gatehouse/package_surface/api_wildcard_test.exs -- "a later drop under the wildcard needs its own name"
  `mix gatehouse.api` on this tree: 23 snapshot(s) match.

## 4. Window

- [x] 4.1 Add the window to `Api.problems`; verify `platform/FR-101/S1` and `S2`, and `mix prepush`.
  Fault-injection: packages/gatehouse/lib/gatehouse/package_surface/api.ex -- set the window's `abrupt` rows to `[]`
  Caught-by: packages/gatehouse/test/gatehouse/api_window_test.exs -- "a row removed with no upgrader and no 30-day-old deprecation fails"
  `mix prepush` not run: the owner allows skipping long gates for this run; the gatehouse suite and `mix precommit` ran.
