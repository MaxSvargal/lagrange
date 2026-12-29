## Why

On the loop host `mix prepush` took 1663 s (MEASURED 2026-11-08). Its static steps ran as a chain in list order: sobelow 77 s, `openspec.check` 55 s, gettext 55 s, `boundary.packages` 50 s, `ansible_lint` about 90 s, and the rest. A step waits for the step listed before it unless it says `after: []`, and only `text`, `doc_links`, `shellcheck`, `ansible_lint`, `boundary.packages`, `gettext` and `ash_codegen` did. Most of the others read sources or the root build and write nothing another step reads, so each wait buys no safety. `mix precommit` has the same chain.

## What Changes

- `Ops.Gates` holds one table, `classes/0`, that gives every static step a class: `:reads` (reads sources or the root build, writes nothing shared), `:writes` (writes a build, `deps` or a shared file) or `:alone` (changes the VM's working directory, environment or Mix project stack: `layers`).
- A `:reads` step needs `compile` and holds back no later step, in `precommit` and in `prepush`, so it starts when `compile` and the `:alone` steps have passed and runs beside every other ready step. A `:writes` step keeps its place in the chain. An `:alone` step runs right after `compile`, before any other static step.
- `source_rules` and `openspec.check` (over 12 s in the gate's own VM) join the steps that hold a lane slot and a machine seat in `prepush`, so the overlap stays inside the lane budget.
- A test fails when a static step of either gate has no class, or a class names no step.
- `package_repeat` keeps `after: ["affected"]`; design D4 says why.

## Non-Goals

- Changing what any step checks, the summary, its step order, the exit code or `_build/prepush.passed`.
- Starting `package_repeat` per package, or overlapping it with `affected`.
- Raising a ceiling or the number of lane slots.

## Impact

- `ops/lib/gates.ex`: the class table and `fan_out/1`.
- Tests: `ops/test/gates/read_only_beside_test.exs`.
- Expected gain: the sum of the read-only steps that now overlap, about 250 s of the 1663 s on the loop host (UNMEASURED; the server run follows the commit).
