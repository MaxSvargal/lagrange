## 1. Preflight

- [x] 1.1 Write `testing/FR-1236/S1` to `S4` first in `packages/gatehouse/test/gatehouse/gate_preflight_test.exs` with fixture checkouts, a fake browser cache and a closed port; S1 is red on the base, where the gate starts its steps. Then add the preflight of design D1 to D5 as step 0, reusing the `testing/FR-1212` checks. Verify S1 to S4. Oracle: checking only that `node_modules` exists passes S1; a serial preflight without per-check timeouts exceeds 10 seconds in S3.
  - Verified: `mix test test/gatehouse/gate_preflight_test.exs` passes S1 to S4.
  Fault-injection: packages/gatehouse/lib/gatehouse/preflight.ex -- the lock-against-install comparison is disabled
  Caught-by: packages/gatehouse/test/gatehouse/gate_preflight_test.exs -- "a lock that moved after the install ends the prepush at 75 before any step"

## 2. Static mode check

- [x] 2.1 Write `testing/FR-1237/S1` and `S2` first in `packages/gatehouse/test/gatehouse/shebang_mode_test.exs` with a temp repository; S1 is red on the base. Then add the `shebang_mode` step of design D6 to the static tier and to the Lagrange step list. Verify S1 and S2. Oracle: reading the work tree's mode instead of the index passes S1 on a checkout where the file was `chmod`-ed but not staged.
  - Verified: `mix test test/gatehouse/shebang_mode_test.exs` passes S1 and S2; `mix gatehouse.table` finds a fix for the step.
  Fault-injection: packages/gatehouse/lib/gatehouse/shebang_mode.ex -- the mode is read from the work tree instead of the index
  Caught-by: packages/gatehouse/test/gatehouse/shebang_mode_test.exs -- "it reads the index, not the work tree"

## 3. First red at once

- [x] 3.1 Write `testing/FR-1238/S1` and `S2` first in `packages/gatehouse/test/gatehouse/first_red_test.exs` with stub steps of set durations; S1 is red on the base, where findings print at the summary. Then add the step-end publish and the `affected` order of design D7. Verify S1, S2 and the keep-going tests of `gates/FR-019`. Oracle: publishing after the slowest step ends fails S1's timing.
  - Verified: `first_red_test.exs` S1 and S2 pass; `gates_test.exs`, `gates_outcome_test.exs` and `risk_order_test.exs` (keep-going and rank order) still pass.
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- the step-end publish is disabled
  Caught-by: packages/gatehouse/test/gatehouse/first_red_test.exs -- "a failing step is printed and recorded when it ends, before the later steps end"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/risk.ex -- a changed test file ranks 1 like its neighbours
  Caught-by: packages/gatehouse/test/gatehouse/first_red_test.exs -- "the diff's own test file ranks before the tests that reach the changed module"

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate fail-a-gate-in-seconds-on-a-missing-input --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic}
  - Verified: precommit (pc5 green), ids (0 collisions), openspec.check and openspec validate --strict all exit 0.

## 5. Modes of the existing scripts

- [x] 5.1 Set mode 100755 on the 8 tracked scripts that are executed directly and shrink the `shebang_mode` allow-list in `ops/lib/gates.ex` to the 18 rendered, sourced or data files, named in `scr/001-templates-keep-mode-100644.md`. {no-behavior: file modes and an allow-list}
  - Verified: `Gatehouse.ShebangMode.run/2` with the new allow-list returns `:ok` on the tree.
  - Fault-injection: `lagrange-status` set back to 100644 with `git update-index --chmod=-x`.
  - Caught-by: `shebang_mode` (`Gatehouse.ShebangMode.run/2`) reported that file with the fixing command; the existing `shebang_mode_test.exs` covers the same rule.

- [x] 5.2 A local preflight check gets a 10 s ceiling; only the database probe keeps the 2 s timeout, so a loaded machine does not turn `git ls-files` or `df` into a gap that stops unrelated gate tests.
  - Verified: `gate_preflight_test.exs` and `gates_since_test.exs` pass; `mix gatehouse.handback` failed on `GatesSinceTest` before this and not after.
  Fault-injection: packages/gatehouse/lib/gatehouse/preflight.ex:52 -- a local check takes the smaller of the database timeout and its own ceiling
  Caught-by: packages/gatehouse/test/gatehouse/gate_preflight_test.exs:322 -- "a local check slower than the database timeout is no gap"

- [x] 5.3 A tracked `package.json` that depends on `playwright` or `@playwright/test` with no tracked `package-lock.json` and no `node_modules/<dep>` fails the preflight, naming the file and `npm install --prefix <dir>`; the tracked-lock case with no `node_modules` ends the prepush at 75 with `npm ci --prefix assets`.
  - Verified: `gate_preflight_test.exs` 13 tests pass, 3 of them new.
  Fault-injection: packages/gatehouse/lib/gatehouse/preflight.ex -- the `Unlocked.gaps` call is replaced by an empty list
  Caught-by: packages/gatehouse/test/gatehouse/gate_preflight_test.exs -- "a Playwright dependency with no tracked lock and no node_modules is a gap"

- [x] 5.4 The unlocked-Playwright check of 5.3 requires only the inputs of the steps the run executes: `Gatehouse.Step` gains `npm`, the package directories whose `node_modules` the step runs, and the gate passes its step list to the preflight, so a run with no step listing `packages/lagrange_browser/priv/template-recorder` starts without its `node_modules`. The lock and browser checks keep covering every tracked lock, as the requirement text says; narrowing those is proposed in `scr/002-require-only-the-inputs-of-the-steps-that-run.md`.
  - Verified: `gate_preflight_test.exs` 14 tests pass, 1 of them new; `gates_test.exs` and `gates_since_test.exs` pass.
  Fault-injection: packages/gatehouse/lib/gatehouse/preflight.ex -- `needed/1` returns no `npm` directories for a run's steps
  Caught-by: packages/gatehouse/test/gatehouse/gate_preflight_test.exs -- "a Playwright dependency with no tracked lock and no node_modules is a gap"
  Fault-injection: packages/gatehouse/lib/gatehouse/preflight/unlocked.ex -- the `dir in needed` filter is bypassed
  Caught-by: packages/gatehouse/test/gatehouse/gate_preflight_test.exs -- "a run with no step that uses the unlocked Playwright package starts without it"

- [x] 5.5 The browser check accepts the `chromium_headless_shell-<rev>` directory, with the revision of the `chromium-headless-shell` entry of `browsers.json`, and keeps accepting a full `chromium-<rev>`; the gap names the headless shell and `playwright install chromium-headless-shell`. Reported 2026-11-16 for `dev1`: the cache held `chromium_headless_shell-1248` and `ffmpeg-1013`, the host role installs only the headless shell (`deployment/FR-358`), and the preflight stopped every prepush at exit 75 asking for `chromium-1248`. The requirement text names "the browser revision the installed Playwright package needs", so it is not contradicted.
  - Verified: `gate_preflight_test.exs` 17 tests pass, 2 of them new.
  Fault-injection: packages/gatehouse/lib/gatehouse/preflight.ex -- the headless shell candidate is dropped from `candidates/1`
  Caught-by: packages/gatehouse/test/gatehouse/gate_preflight_test.exs -- "a cache holding only the headless shell passes"

- [x] 5.6 The lock and browser checks of `testing/FR-1236` follow the run's steps as 5.4's unlocked check does (SCR-002): `Gatehouse.Preflight` checks a tracked `package-lock.json`, and the browser its Playwright needs, only when a step of the run lists its directory in `npm`, and every one when the caller passes no steps; the gatehouse steps that run a product's assets or its browser tier declare `npm: ["assets"]`. Write `testing/FR-1236/S5` first in `packages/gatehouse/test/gatehouse/gate_preflight_test.exs`; it is red on the base, which names the unread lock. Verify `gate_preflight_test.exs` and `gates_test.exs`. Oracle: `needed/1` bypassed for the lock check names `tools/package-lock.json` in S5.
  Fault-injection: packages/gatehouse/lib/gatehouse/preflight.ex -- `in_run/2` returns every lock directory, so the lock and browser checks ignore the run's steps
  Caught-by: packages/gatehouse/test/gatehouse/gate_preflight_test.exs -- "a lock no step lists passes unnamed, one a step lists exits 75 naming it"
