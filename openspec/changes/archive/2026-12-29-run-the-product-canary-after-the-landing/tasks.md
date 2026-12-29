## 1. The prepush builds only the blocking product (`testing/FR-295`, `testing/FR-1043`)

- [x] 1.1 Measure the `example` build in `mix prepush`: run `Ops.Canary.report/1` at a clean head with a warm `tmp/canary/example` and with a cold one, and record in `docs/agents/measurements.md` and in design.md Context, as `MEASURED <date>`, both wall times and the machine's load. Done when both numbers are written. If either is over 120 s, the hand-back proposes a separate SCR that names the number and options; this change does not move `example`. {no-behavior: a measurement}
- [x] 1.2 Write `testing/FR-295/S8` and `S10` and `testing/FR-1043/S4` first in `ops/test/canary_test.exs` and `ops/test/canary_removed_package_test.exs`, red on the base; then make `Ops.Canary.in_push/1` return the blocking products whatever the pre-push hook holds, delete `after_push?/1`, `after_push/3`, `landed?/4`, `print_last/1` and the `--after-push` option, and retitle the `canary` step in `ops/lib/gates.ex`. Done when the three scenarios are green and `rg -n "after_push|print_last" ops` finds nothing. Verify: `mix test ops/test/canary_test.exs`.
  Fault-injection: ops/lib/canary.ex -- `in_push/1` returns every product.
  Caught-by: ops/test/canary_test.exs -- "a prepush builds only the blocking products".
- [x] 1.3 Record in `docs/agents/measurements.md`, as `MEASURED <date>`, the removal check's time on a pushed range that removes a package, with warm and cold clones. Done when the line holds both numbers and design.md Context cites them. {no-behavior: a measurement}

## 2. The landed run (`testing/FR-295`, `deployment/FR-419`)

- [x] 2.1 Write `testing/FR-295/S9` first in `ops/test/canary_landed_test.exs` over fixture products, one blocking, then add `mix lagrange.canary --landed SHA --host`: a detached worktree of SHA, every non-blocking product built through `Ops.Canary.run/3`, the lines printed, the outcome returned with a `failed` list of `PRODUCT:STEP`. Done when S9 is green.
  Fault-injection: ops/lib/canary.ex -- the run builds the checkout's working tree and not the named sha.
  Fault-injection: ops/lib/canary.ex -- it builds the blocking product too.
  Caught-by: ops/test/canary_landed_test.exs -- "the landed commit is built where it landed".

- [x] 2.2 Write `deployment/FR-419/S4` first, then add the never-built list (`axonn`) to `Ops.Canary` and apply it under `--host` before `fetch/3`. Done when S4 is green over a recording `git`.
  Fault-injection: ops/lib/canary.ex -- the skip runs after `fetch/3`.
  Fault-injection: ops/lib/canary.ex -- the list is read from the canary file.
  Caught-by: ops/test/canary_landed_test.exs -- "axonn is skipped by name before any fetch".

## 3. The host (`deployment/FR-418`, `deployment/FR-419`)

- [x] 3.1 Write `deployment/FR-418/S1` to `S4` first in `packages/lagrange_host/test/loop_host_canary_test.exs`, then add the `canary:` row key, the `post-receive` template branch, `lagrange-canary.path` and `lagrange-canary.service` for the prepush account, and the converge tasks, idempotent. Done when S1 to S4 are green. Settle first which existing unit holds the account's heavy-run hold (`Gatehouse.HeavyRun`), and record the answer in design.md D5.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2 -- the hook writes the request for every ref.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-canary -- it removes the request unconditionally at the end of a run.
  Caught-by: packages/lagrange_host/test/loop_host_canary_test.exs -- "another ref starts nothing" and "two landings during a run build only the newest".
- [x] 3.2 Write `deployment/FR-419/S1`, `S2`, `S3` and `S5` first, then add the `lagrange-canary` helper: it runs `mix lagrange.canary --landed SHA --host` in the hold and ends with one `lagrange-verdict end canary SHA RUN EXIT repo=lagrange failed=... log=... status=...` row. Done when S1 to S5 are green and a killed run is `lost` at boot.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-canary -- a failing non-blocking product writes `red`.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-canary -- a failed fetch writes no `failed` entry.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-canary -- the blocking product is built on the host.
  Caught-by: packages/lagrange_host/test/loop_host_canary_test.exs -- "a failing product is named in a warned row", "a blocking product is not rebuilt on the host" and "a product that cannot be fetched is named".
- [x] 3.3 Prove that the role holds no Axonn mirror, clone or key for the canary account. Done when a test in `loop_host_canary_test.exs` fails on a default or a template that names the product. 
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml -- a row added to the role defaults names `axonn`.
  Caught-by: packages/lagrange_host/test/loop_host_canary_test.exs -- "axonn is on no host row".

## 4. The real host

- [x] 4.1 With the orchestrator's go-ahead, converge dev1 through its host role, land a harmless commit and record `MEASURED <date>`: the wall time from the landing to the canary row, the products' lines and the host load. Done when `docs/agents/measurements.md` holds the line and `lagrange-verdicts` shows the row. Axonn source must not be put on dev1. {no-behavior: a measurement and a converge} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
- [x] 4.2 Update `docs/agents/gates.md` for the landing canary and the verdict row. Done when `mix docs.rules` passes. {no-behavior: documentation}

## 5. Gates

- [x] 5.1 Run `mix precommit`, `mix gatehouse.openspec.check` and `openspec validate run-the-product-canary-after-the-landing --strict`; verify each exits 0. {no-behavior: gate runs}
