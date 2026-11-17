## Context

**What `mix prepush` runs today.** The `canary` step (`ops/lib/gates.ex`, `Ops.Canary.report/1`) builds every product when the pre-push hook does not hold the marker `mix lagrange.canary --after-push`. The hook lacks it: `speed-up-the-dev-loop` tasks 6.1 to 6.3 wrote the Mac-side background run, and the hook patch is a person step nobody applied. MEASURED 2026-11-17, train `land-1117c`: the step took 4237 s (affected: 3338 s) and ended `warned`.

**What stays in the step.** The blocking product `example` (`testing/FR-1176`) builds in the push gate as before; MEASURED 2026-11-17 on the Mac (load 33 to 42): 111 s cold and 24 s warm, both under the 120 s bar, so it stays. The rest of the step is the removal check. `Ops.Canary.removed/2` reads each product's `mix.exs` files and compares them with the packages the pushed range deleted (`testing/FR-1043`). MEASURED 2026-11-17 on the Mac: `git fetch` of a warm Axonn clone 5.18 s, of Reelsberry 2.40 s, run in parallel (the longer governs); parsing the 7 `mix.exs` files 15 ms with `Code.string_to_quoted/1`. It runs only when the range removes a package, so a normal prepush pays 0 s for it. MEASURED 2026-11-17 on the Mac (load 36 to 38): cold clones of both git products in parallel 24.1 s, warm fetches 3.3 s (Axonn) and 1.2 s (Reelsberry).

**What exists on the host.** The loop account's nightly `lagrange-green-full.timer` and `lagrange-green-full.service` (`deployment/FR-295`) are the only scheduled proof; `deployment/FR-258` removed the old per-push `lagrange-green.path`, so no push starts a proof. The mirror holds a `post-receive` hook only for a row with `forward:` (`deployment/FR-303`). `lagrange-verdict` appends rows (`deployment/FR-359`) and accepts `failed=`, `log=`, `repo=` and a `status` override.

"The rest after the push lands" is the Mac-side `--after-push` run of `speed-up-the-dev-loop`; no host mechanism runs it. This change adds one, reusing the host's verdict stream, heavy-run hold and path-unit pattern.

## Decisions

**D1. The prepush keeps the blocking builds and the removal check.** A blocking product is a guard, and the owner agreed to move only the warn-only builds. `in_push/1` keeps its blocking filter and loses its wait on the hook marker, which nothing writes. The refusal needs only fetches and a parse, 5.2 s at worst when it runs, and it must stay before the push: after a landing, a removed package cannot be put back by refusing. Every non-blocking product leaves the step.

**D2. A request file and a path unit, not a long hook.** The hook only writes the sha and returns, so a push never waits for a build (the forward hook already works the same way, in the background). A `PathChanged` unit on the request starts the service. The request is written by rename so the unit sees a whole file. The service builds the newest sha and removes the request only when it still names that sha, so a landing during a run leaves the request and the unit starts the next run. Shas between are never built: the canary tells whether the head works, not each commit.

**D3. One verdict row, with product and step in `failed`.** `lagrange-verdict` takes `failed=` as a comma list, so each entry is `PRODUCT:STEP`. The sha is the row's own sha. The status uses the `status` override: `warned` for non-blocking failures, which the orchestrator's watch prints and does not treat as red; never `red`: the host builds only non-blocking products, and the in-repo `example` of `testing/FR-1176` stays in the push gate. A product that cannot be fetched is `PRODUCT:fetch`.

**D4. Axonn is skipped in code, before the fetch.** The list is a constant of `Ops.Canary` used when `--host` is set, not data in `ops/canary.exs`, so editing the canary file cannot re-enable it. The skip happens before `fetch/3`, so no clone, mirror or key is touched. The role defines no Axonn mirror or key for the canary account; a test greps the role's defaults for the product's name. The canary file keeps Axonn for the Mac's manual `mix lagrange.canary`.

**D5. The run sits in the heavy-run hold.** The product builds are the heaviest thing after a proof; `Gatehouse.HeavyRun.hold/2` serializes them with the nightly and prepush runs on dev1, so a landing's canary never starts beside a proof that would fail on load. Settled in task 3.1: the unit that holds it is the heavy-run queue's door, `mix gatehouse.heavy --`, which `lagrange-canary` runs in the account's own clone `~/canary/<repo>` (not a prepush seat, so a landing never touches a run's clone); `LAGRANGE_CANARY_HEAVY` replaces it in tests.

**D6. The Mac-side after-push code is deleted.** `Ops.Canary.after_push/3`, its `landed?` polling, the `@after_push` marker check, `print_last/1` and the `--after-push` option have no caller once the host runs the canary. The catch-ledger `canary` row is replaced by the verdict row.

## Reuse record

- `Ops.Canary.run/3`, `build/3`, `outcome/3`, `line/1` and `check_out/3` for the build itself.
- `Ops.Canary.removed/2` unchanged.
- `lagrange-verdict`, the host verdict stream and `lagrange-verdicts --follow` for the result.
- `Gatehouse.HeavyRun.hold/2`.
- The loop_host role's user-unit templates and `post-receive.j2`.

## Alternatives

- **Start the canary from the Mac's `.githooks/pre-push`.** It is a protected path, a person step, and it runs the products' builds on the machine that proves the next landing.
- **Move `example` too, as a red row.** It would turn a blocking guard into a report.
- **Run the canary inside `lagrange-green` or the nightly proof.** The nightly is once a day; a landing broken for a product would be reported up to 24 hours late.
- **Build every landed sha.** A queue of intermediate commits for a result nobody reads; the newest head is the question.

## Risks

- A product red on dev1 only because dev1's environment lacks a service its suite needs. The row carries the log; classification of such a row is `env` by `coding-loop/FR-354`.
- `speed-up-the-dev-loop` and `run-the-products-suites-in-the-canary` also modify `testing/FR-295`. This change does not wait for them: their open tasks stay with them, and a spec change request in each (`speed-up-the-dev-loop` `scr/003` and `run-the-products-suites-in-the-canary` `scr/002`) names what this change supersedes. Whichever archives last holds the requirement text; the SCRs ask both to carry this change's block.
