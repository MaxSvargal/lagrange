## Context

Risk text F of lane lgriskdrafts2-1128: whole-tree checks run on every train, not only when affected selects them.

## Decisions

- D1: two marks, one rule. The tag `:tree_check` is explicit; the wildcard rule finds the checks nobody tagged. A test the wildcard rule finds and that carries no tag is printed once per selection (`tree check by wildcard: FILE`) so the tag can be added.
- D2: the checks are taken per touched app, not for the whole repository: a whole-tree check reads its own app's tree, and an app the diff does not touch cannot have gained a file.
- D3: a wildcard literal is expanded again at selection time for the added and removed paths of the diff (cheap: a match of the diff's paths against the pattern), not read from the scan cache.

## Evidence

- MEASURED in `/home/dev2/orch/prepush-train143-1128.log` (read only), 2026-11-28: line 888 `390 of 2100 test files selected`; lines 1306 to 1330 `lagrange_loop-r2-9of11+1 FAILED`, `test/async_modules_test.exs:30`, `left: ["lagrange/loop/heal_diverged_base_test.exs"]`, `Result: 44/45 passed`.
- REPORTED by lane lgready-1128 (`~/lanes/lgready-1128.md`): its affected runs selected `333 of 2093` and `112 of 2093` test files and passed; the check was not among them.
- Code read on origin/main: `lagrange@e54eca443:packages/lagrange_loop/test/async_modules_test.exs:17` (the wildcard over the test tree), `lagrange@e54eca443:packages/lagrange_loop/test/async_modules_test.exs:30` (the failing test), `lagrange@e54eca443:packages/lagrange_loop/test/lagrange/loop/heal_diverged_base_test.exs:3` (`async: true`), `lagrange@e54eca443:packages/lagrange_loop/test/lagrange/loop/heal_diverged_base_test.exs:60` (`capture_io(:stderr`), `lagrange@e54eca443:packages/gatehouse/lib/gatehouse/tests/closure.ex:893` (wildcard literals expanded at scan), `lagrange@e54eca443:packages/gatehouse/lib/gatehouse/tests/affected.ex:406` (scan cache).
- `git log` of the heal test: added in 20b37eb1c (lane lgready-1128), on main at e54eca443, so main is red on `async_modules_test.exs:30` today (a base finding for the owner of `heal-a-diverged-loop-base`).
