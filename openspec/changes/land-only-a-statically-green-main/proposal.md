## Why

See design.md, Evidence. RESHER, 2026-12-18: bulk landings through `mix gatehouse.hotfix.land
--skip-tests` and person commits put unformatted files and 12 new credo
findings on main. From then on every loop agent's precommit was red on files it
never touched: 46 of 68 task verdicts in 24 h were `outcome: red_agent, class:
lint`, with findings in `.gatehouse.exs` and other files outside the tasks'
diffs, and nothing landed. The orchestrator raised the RESHER pin by hand six
times (`~/manual/pin.sh`) because the after_main pin raise failed on the same
causes and on `include_sources` in
`packages/lagrange_kernel/lib/lagrange/product/upgrade.ex`, whose
`Rewrite.read!` gives each file 5 s and failed under load 170 on 64 cores. A
property test never compiled for days because `for ... <- items, do: %{}` as a
bare argument did not parse. The owner: every workaround and script the loops
need is to be built into the platform and automated.

## What Changes

- `Gatehouse.StaticCheck` and `mix gatehouse.static`: the parse of every
  tracked `.ex`/`.exs` file, then the gate's `compile`, `format` and `credo`
  steps. `gatehouse.hotfix.land` (with `--skip-tests` too), `mix
  lagrange.ship` and the loop lander (`Lagrange.Loop.Land`) run them on the
  merged tree and refuse red (`gates/FR-1992`).
- The precommit `format` step refuses any unparseable tracked file, fixtures
  and tests included (`gates/FR-1993`).
- A red whose findings all lie outside the task's diff is `red_main`: it parks
  as main's, spends no retry, and resumes once main's static steps are green;
  `lagrange.upgrade` and the pin raise keep the raised pin on it
  (`coding-loop/FR-10187`).
- The watch judges each new main tip once with the static steps; a red tip
  opens the main repair at once (`coding-loop/FR-10188`).
- The upgrade reads a product's sources only when a step applies, with no
  per-file timeout, and names every unparseable file at once (`platform/FR-373`).

## Impact

`packages/gatehouse`, `packages/lagrange_loop`, `packages/lagrange_kernel`,
`packages/lagrange_gen`, `ops`. `trainq express` is not gated here yet (task 1.4).
