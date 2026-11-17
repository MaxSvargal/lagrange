## 1. The prepush builds no product (`testing/FR-295`, `testing/FR-1043`)

- [ ] 1.1 Write `testing/FR-295/S5`, `testing/FR-295/S7` and `testing/FR-1043/S4` first in `ops/test/canary_test.exs` and `ops/test/canary_removed_package_test.exs`, red on the base; then make the `canary` step of `ops/lib/gates.ex` run `Ops.Canary.removed/2` only, delete `in_push/1`, `after_push?/1`, `after_push/3`, `landed?/4`, `print_last/1` and the `--after-push` option, and retitle the step. Done when the three scenarios are green and `rg -n "after_push|print_last|in_push" ops` finds nothing. Verify: `mix test ops/test/canary_test.exs`.
  Fault-injection: `Ops.Canary.report/1` keeps calling `run/3` for the blocking product.
  Caught-by: `ops/test/canary_test.exs`, "a prepush builds no product".
- [ ] 1.2 Record in `docs/agents/measurements.md`, as `MEASURED <date>`, the removal check's time on a pushed range that removes a package, with warm and cold clones. Done when the line holds both numbers and design.md Context cites them. {no-behavior: a measurement}

## 2. The landed run (`testing/FR-295`, `deployment/FR-419`)

- [ ] 2.1 Write `testing/FR-295/S6` first in `ops/test/canary_landed_test.exs` over a fixture product, then add `mix lagrange.canary --landed SHA --host`: a detached worktree of SHA, every product built through `Ops.Canary.run/3`, the lines printed, the outcome returned with a `failed` list of `PRODUCT:STEP`. Done when S6 is green.
  Fault-injection: the run builds the checkout's working tree and not the named sha.
  Caught-by: `ops/test/canary_landed_test.exs`, "the landed commit is built where it landed".
- [ ] 2.2 Write `deployment/FR-419/S4` first, then add the never-built list (`axonn`) to `Ops.Canary` and apply it under `--host` before `fetch/3`. Done when S4 is green over a recording `git`.
  Fault-injection: the skip runs after `fetch/3`, and then the list is read from the canary file.
  Caught-by: `ops/test/canary_landed_test.exs`, "axonn is skipped by name before any fetch".

## 3. The host (`deployment/FR-418`, `deployment/FR-419`)

- [ ] 3.1 Write `deployment/FR-418/S1` to `S4` first in `packages/lagrange_host/test/loop_host_canary_test.exs`, then add the `canary:` row key, the `post-receive` template branch, `lagrange-canary.path` and `lagrange-canary.service` for the prepush account, and the converge tasks, idempotent. Done when S1 to S4 are green. Check first which existing unit the account's heavy-run hold uses.
  Fault-injection: the hook writes the request for every ref, and then it removes the request unconditionally at the end of a run.
  Caught-by: `packages/lagrange_host/test/loop_host_canary_test.exs`, "another ref starts nothing" and "two landings during a run build only the newest".
- [ ] 3.2 Write `deployment/FR-419/S1`, `S2`, `S3` and `S5` first, then add the `lagrange-canary` helper: it runs `mix lagrange.canary --landed SHA --host` in the hold and ends with one `lagrange-verdict end canary SHA RUN EXIT repo=lagrange failed=... log=... status=...` row. Done when S1 to S5 are green and a killed run is `lost` at boot.
  Fault-injection: a failing non-blocking product writes `red`, and a failed fetch writes no `failed` entry.
  Caught-by: `packages/lagrange_host/test/loop_host_canary_test.exs`, "a failing product is named in a warned row" and "a product that cannot be fetched is named".
- [ ] 3.3 Prove that the role holds no Axonn mirror, clone or key for the canary account. Done when a test in `loop_host_canary_test.exs` fails on a default or a template that names the product. 
  Fault-injection: a row added to the role defaults names `axonn`.
  Caught-by: `packages/lagrange_host/test/loop_host_canary_test.exs`, "axonn is on no host row".

## 4. The real host

- [ ] 4.1 With the orchestrator's go-ahead, converge dev1 through its host role, land a harmless commit and record `MEASURED <date>`: the wall time from the landing to the canary row, the products' lines and the host load. Done when `docs/agents/measurements.md` holds the line and `lagrange-verdicts` shows the row. Axonn source must not be put on dev1. {no-behavior: a measurement and a converge}
- [ ] 4.2 Write the spec change request that tells `speed-up-the-dev-loop` its tasks 6.1 to 6.3 and scenarios `testing/FR-295/S5` to `S7` are superseded, and update `docs/agents/gates.md`. Done when `mix docs.rules` passes. {no-behavior: documentation}

## 5. Gates

- [ ] 5.1 Run `mix precommit`, `mix gatehouse.openspec.check` and `openspec validate run-the-product-canary-after-the-landing --strict`; verify each exits 0. {no-behavior: gate runs}
