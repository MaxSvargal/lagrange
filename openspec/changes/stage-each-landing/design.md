## Context

See proposal.md, Why. The tree read is `server/main` at `fa7d157341`.

- `Lagrange.Loop.Staging.tick/4` checks the cheap rules in `stable/5` (holds, revert, landing, nothing new, `quiet_minutes` defaulting to 30 at `packages/lagrange_loop/lib/lagrange/loop/staging.ex:231`), then `prepush/3` reads `Verdicts.fetch(root, tree, "prepush")`: `ok` deploys, any other status waits, none starts a grade in a process of its own (`coding-loop/FR-320`, one per candidate, older candidates cancelled). A `handback` or `precommit` verdict on the same tree is ignored.
- The deploy runs inside the tick, so a tick that deploys blocks the next one; heads that land meanwhile are seen together by the next tick.
- `Lagrange.Loop.Config` defaults `staging:` to `[host: nil, quiet_minutes: 30, smoke: [], deploy: nil, release: nil]` (`packages/lagrange_loop/lib/lagrange/loop/config.ex:182`).
- The land queue's finish gate is `Gatehouse.OpenSpec.Land.Steps.gate_steps/0 = [:handback, :prepush]`; `run_step(:prepush)` runs locally or on a remote seat (`coding-loop/FR-682`, `land: [proof: :remote]`).
- `mix lagrange.land --batch NAME --push` (`ops/lib/land_batch.ex`) queues `mix prepush` as a heavy run on the merged batch, waits on it, imports its pass and pushes `main` and `green` together.
- The out-of-turn deploy is `mix lagrange.loop deploy --staging --by WHO` (`Staging.call/3`); it raises on a refusal or a failure.

## Goals / Non-Goals

**Goals:** each landing reaches staging as soon as its own gate passed; `prepush` grades the base in the background and a red becomes a fix item; one landing path for the loop, the land queue and the batch lander, each followed by the same staging deploy.

**Non-Goals:** see proposal.md.

## Decisions

### D1. Stable means the landing gate passed on the tree, read from the verdict record

The verdict record keyed by tree (`testing/FR-1034`) is the one source of truth. A head is stable for staging when its tree holds a `handback` verdict `ok` or `pending-heavy` (the hand-back passed its light steps; heavy ones are left to `prepush`) or a `prepush` verdict `ok`. `prepush/3` becomes `landed/3`: it reads `handback` first, then `prepush`, and only when neither is recorded starts the grade as today (`coding-loop/FR-045/S4`). That keeps a person's direct push fail closed: a head no gate ever saw is graded before it is staged.

A `prepush` verdict `failed` no longer stops the deploy of a tree with a passing `handback`. Remove over toggle: there is no `require_prepush:` key; the wait is gone.

Alternative: stage on any landed head without reading a verdict. Rejected: a person's push carries no gate, and the verdict record already says which trees passed.

### D2. `quiet_minutes` defaults to 0, and coalescing comes from the tick

The default moves to 0; a product that wants a window still sets it. No deploy queue is added: the deploy runs inside the tick, so the landings during one deploy are all behind the base head when the next tick reads it, and that tick deploys the newest stable head once, its tag naming every change since `refs/deploy/staging` (the tag text already lists them). A head between is never deployed alone.

### D3. `prepush` grades the base apart from the deploy

The grade machinery of `coding-loop/FR-320` is reused as is: one process per candidate, the older candidate cancelled, routed to the seat that finishes first (`coding-loop/FR-729`). What changes is when it starts: each tick with `staging: [host:]` set starts a grade of the base head when its tree has no `prepush` verdict, whether or not the deploy waits on it, and the tick goes on to the deploy. Cancelling the older candidate gives "the newest head only".

When a grade records `failed` on a head of the base, the tick opens one inbox item (`Inbox.open/2`, kind `prepush_red`, addressee `orchestrator`, key `prepush-red:HEAD`) naming the head, the failed steps and their first findings from the verdict's `failed` list. When a later head's grade records `ok`, `Inbox.close(root, "prepush-red:", [])` closes them all. No hold is set. The production deploy needs nothing new: it already requires a green `prepush` on the tree it deploys (`deployment/FR-1496` and the person's `mix host.deploy`), so a red base holds production by itself and never staging.

### D4. The land queue's finish gate is the hand-back alone

`gate_steps/0` becomes `[:handback]`. `run_step(:prepush)`, the remote proof (`coding-loop/FR-682`) and the `land: [proof:, proof_attempts:, proof_retry_s:]` keys lose their only caller and are deleted, with their tests; the remote seat stays reachable through the background grade (D3), which already routes to seats. The `handback` verdict the finish gate records is on the tree the lander fast-forwards, so D1 reads it at staging.

After the compare-and-swap of the base succeeds, the lander runs `mix lagrange.loop deploy --staging --by orchestrator` in the base checkout through its command runner when the repository's `loop:` section sets `staging: [host:]`, and prints the command's last line. Its exit status is reported, never returned: the landing stands. gatehouse_openspec does not depend on lagrange_loop, so a shell command keeps the direction of the dependency.

### D5. The batch lander pushes `main` on the hand-back and `green` on a later pass

`mix lagrange.land --batch NAME --push` runs `mix gatehouse.handback` on the merged batch instead of waiting on the heavy `prepush`, pushes `main` when it passes, queues `mix prepush` as a heavy run without waiting, then runs the same staging deploy as D4. `green` moves at the start of the next `mix lagrange.land` run to the newest commit of `main` whose tree holds a `prepush` verdict `ok`, imported by `PassImport` as today. One source of truth again: the verdict record decides `green`.

### Reuse record

| Candidate | Use |
|---|---|
| `Staging` grade process, cancel-older, seat routing (`coding-loop/FR-320`, `FR-729`) | adopted: the background `prepush` |
| `Gatehouse.Verdicts.fetch/3` | adopted: the stability rule and `green` |
| `Inbox.open/2` dedupe by key, `Inbox.close/3` by prefix | adopted: the red item and its closing |
| `Staging.call/3` through `mix lagrange.loop deploy --staging` | adopted: the deploy after a landing outside the loop |
| `PassImport.import_pass/5` | adopted: `green` from an imported pass |
| the lander's remote proof (`coding-loop/FR-682`) | rejected: no prepush runs at landing; deleted |
| a deploy queue per landing | rejected: D2 |
| a `require_prepush:` switch | rejected: remove over toggle |

### Enforcement

Each rule is graded by a scenario of `contract.yaml` with a scripted command runner and a scripted grade; no host and no model are reached.

## Risks / Trade-offs

- [A landing whose own tests pass but which breaks another package reaches staging] → that is the owner's trade: staging is where it is seen first; the background `prepush` opens the item within one grade and production stays on the last green tree.
- [A base that moved between the hand-back and the merge leaves the landed tree without a `handback` verdict] → D1 falls back to a `prepush` for that head: slower, never wrong.
- [`block-the-next-landing-on-a-red-full-run` (approved, 0 of 13) blocks landings on a red full run] → this change does not stop it; if it lands, a red `prepush` blocks the next landing and staging waits with it. See Related changes.
- [Deleting the remote proof removes code an approved change built] → Related changes asks for the amendment.

## Migration Plan

1. Ship; a repository that sets `quiet_minutes` keeps its window, one that does not deploys at once.
2. Lagrange's `.gatehouse.exs` drops `proof:` from `land:`; Axonn sets `loop: [staging: [host: :prod, instance: "axonnstage"]]` once `run-a-staging-instance-of-a-product` is converged.
3. Rollback: revert the change; the verdict record is unchanged in shape.

## Forward review

### Related changes

- `run-a-staging-instance-of-a-product` (draft, this lane): `--instance`, used by `coding-loop/FR-2061`.
- `serve-a-products-staging-beside-its-production` (approved, 0 of 15): its `coding-loop/FR-308` (`staging: [instance:]`) is superseded by `coding-loop/FR-2061`; recommended amendment drops it.
- `land-a-green-lane-without-the-orchestrator` (approved, 6 of 9): `coding-loop/FR-682` is superseded by D4; recommended amendment drops it.
- `block-the-next-landing-on-a-red-full-run` (approved, 0 of 13): contradicts "a landing waits for no prepush" when its full run is `prepush`; the orchestrator decides whether it stays (open question in the hand-back).
- `start-a-repair-run-on-a-red-main` (approved, 0 of 3): acts on the red item of D3.
- `grade-staging-outside-the-watch-tick` (approved, 4 of 5) and `read-one-prepush-verdict-per-tree-at-staging` (approved, 0 of 4): the grade and the verdict read this change builds on; tasks 1.x land after their remaining tasks or rebase on them.
- `deploy-a-products-main-after-its-green-landing` (approved, 2 of 3): production on green, unchanged.

### Options

Two-way door: every decision is a default or a gate order that a revert restores.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| Stage on the hand-back, prepush in the background (chosen) | ~300 lines | one grade per newest head | a cross-package break on staging for one grade | ~300 |
| Keep prepush before staging, shorten quiet only | ~5 lines | staging lags by a prepush per landing | owner's wait stays | ~5 |
| Stage every landed head with no verdict read | ~50 lines | none | a person's ungated push reaches staging | ~50 |

Switch if: staging breaks more than once a day from cross-package failures; then the hand-back takes the affected packages' tests.

### Load and time budget

Per landing: one staging deploy (minutes, as today) and at most one `prepush` grade on the newest head, the older one cancelled. The lander adds one command after the merge.

### Complexity

O(1) verdict reads per tick; the item close is O(open items).

### Resource bounds

One grade process per root at a time (cancel-older); one deploy at a time (inside the tick).

### Recursion and re-entry

The lander's staging deploy runs `Staging.call/3`, which refuses during a landing in progress; the lander runs it after releasing the landing, so it never refuses itself.

### Failure and degraded mode

A failed staging deploy sets the hold `staging` and opens its item (`coding-loop/FR-046`, unchanged); the landing stands. A grade that cannot start waits out the backoff of `coding-loop/FR-320`.

### Security and tenancy

No new credential; the deploy runs as the runner, as today.

### Public interface

Changed: the `quiet_minutes` default; the lander's finish gate; `mix lagrange.land --batch --push` moves `main` without `green`. New: `staging: [instance:]`, the `prepush_red` item. Removed: `land: [proof:, proof_attempts:, proof_retry_s:]`.

### Observability

The lander prints the staging tag or failure; `mix lagrange.loop log --staging` lists deploys as today; the red item is in the orchestrator's inbox.

### Second and third step

The repair run of `start-a-repair-run-on-a-red-main` picks up the red item; staging per instance lets a product run its staging beside production.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/staging.ex` (`tick/4`, `stable/5`, `prepush/3`, `grade/4`, `call/3`, `rollback/4`), `packages/lagrange_loop/lib/lagrange/loop/config.ex:182`, `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex` (`deploy_staging/1`), `packages/gatehouse_openspec/lib/gatehouse/open_spec/land/steps.ex:29`, `ops/lib/land_batch.ex:197-250`.

## Answers to the draft's open questions (orchestrator, 2026-12-06)

The owner accepted every proposal and spec on 2026-12-06 (translated): "Yes, I accept all the proposals and specs, implement them." The answers below follow from that line and from the owner's words quoted in the proposal.

1. `serve-a-products-staging-beside-its-production` is amended to depend on these two changes: FR-334's `release` key, FR-337 and FR-308 are dropped there. The amendment goes through its own draft; it does not hold this change.
2. FR-2062 stays as written. A landing waits for no `prepush` ("Prepush is an asynchronous process"), so the lander's finish gate and `lagrange.land --batch` drop it, and the remote proof of FR-682 goes with it.
3. `block-the-next-landing-on-a-red-full-run` is narrowed to production: a red full run holds the production deploy and opens a fix item; it never blocks a landing or a staging deploy. The narrowing goes through its own draft.
4. The domain is the one serving today, `stage.axonn.io` (with `frames-<zeros>.stage.axonn.io` and `gallery.stage.axonn.io`), kept as row data.
