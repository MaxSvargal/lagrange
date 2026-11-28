## Why

The `canary` step of `mix prepush` (`ops/lib/gates.ex:250`) took 4237 s on the Mac, MEASURED 2026-11-17, train `land-1117c`. It was the longest step of the run, longer than `affected` at 3338 s. Its result was `warned` only: the Axonn and Reelsberry precommits failed, so the step blocked nothing, and it cost about 70 minutes per prepush.

`speed-up-the-dev-loop` (`testing/FR-295`, tasks 6.1 to 6.3) already moved the non-blocking products out of the push. It did so with a background run that the Mac's `.githooks/pre-push` would start after the push. That hook is a protected path, its patch is a person step, and the hook does not hold the marker `mix lagrange.canary --after-push` today. So the gate builds every product as before, and the Mac builds products after its own prepush on the same machine that is proving the next landing.

The owner decided on 2026-11-17 to move the product builds out of `mix prepush` into a check that runs on dev1 after the push lands.

## What Changes

- **`mix prepush` builds only the blocking product.** The in-repo `example` product stays: it is a blocking check, and a blocking check is not made a report. Every other product leaves. The `canary` step also keeps the static refusal of a removed package a product still names (`testing/FR-1043`). It reads each product's `mix.exs` files and builds nothing. MEASURED 2026-11-17 on the Mac with warm clones: fetching the two products took 5.2 s (Axonn) and 2.4 s (Reelsberry) in parallel, and parsing their 7 `mix.exs` files took 15 ms. The step runs it only when the pushed range removes a package.
- **A landing starts the canary on dev1** (`deployment/FR-418`). The mirror's `post-receive` hook writes the landed sha to a request file and returns. A path unit of the loop account starts a oneshot service that builds the products at that sha, inside the heavy-run hold.
- **The result is a verdict row** (`deployment/FR-419`), `warned` when a product failed and never `red`, since no product the host builds blocks a push. It lands in the host verdict stream that `lagrange-verdicts --follow` prints and that the orchestrator's watch already reads. It names each failed product and step as `PRODUCT:STEP`, the Lagrange sha and the log.
- **Axonn is never on dev1.** The host canary skips every product named in a fixed list, `axonn`, before it fetches anything. It never clones, fetches, mirrors or builds it.
- **The Mac code that waited for a landing is deleted.** `Ops.Canary.after_push/3`, `--after-push`, the pre-push marker check and `print_last/1` go (`in_push/1` stays, its blocking filter no longer waiting on the marker), as do the scenarios `testing/FR-295/S5` to `S7` of `speed-up-the-dev-loop` that described them.

## Capabilities

### Modified Capabilities

- `testing`: `testing/FR-295` (where and when the products are built, what a prepush runs) and `testing/FR-1043` (the removal check builds nothing).

### New Capabilities

None. Two requirements join `deployment`: `deployment/FR-418` and `deployment/FR-419`.

## Non-Goals

- Changing what blocks a push. A blocking product still fails the push in `mix prepush`; the host builds only the products that do not block, and its result holds no push.
- Building Axonn anywhere but on the Mac. It stays out of the host canary; the Mac's `mix lagrange.canary` still builds it on request.
- Changing the nightly whole proof (`deployment/FR-295`) or the green move.

## Impact

- `ops/lib/canary.ex`, `ops/lib/gates.ex` (the `canary` step), `ops/lib/mix/tasks/lagrange.canary.ex`, `ops/canary.exs` (unchanged data), and tests under `ops/test/`.
- `packages/lagrange_host/priv/ansible/roles/loop_host/`: the `post-receive` template, a `lagrange-canary` helper, `lagrange-canary.path` and `lagrange-canary.service` units, defaults, and `packages/lagrange_host/test/loop_host_canary_test.exs`.
- `docs/agents/gates.md`, `docs/agents/measurements.md`.
- Two spec change requests, `speed-up-the-dev-loop` `scr/003` and `run-the-products-suites-in-the-canary` `scr/002`, withdraw what this change supersedes. This change depends on neither landing first.

## Consumers

- Reelsberry (a product of `ops/canary.exs`): its build and suite run on dev1 after each landing, and a failure is a `warned` verdict row naming `reelsberry:STEP`.
  Cost: none to its push; its failures reach the orchestrator through the stream.
  Escape hatch: `LAGRANGE_CANARY=0` skips the Mac's manual run.
- Axonn: its build leaves every landing and is not run on dev1 at all.
  Cost: its failures are no longer printed after each landing.
  Escape hatch: the Mac's `mix lagrange.canary` still builds it on request.
- RESHER: no canary product.
  Cost: none.
  Escape hatch: none needed.
