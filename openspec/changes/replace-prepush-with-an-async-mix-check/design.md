## Context

The full proof ran in four places inside the loop (finish gate, staging grade, pin bump default, dependency lane) and in one place outside it that worked rarely (the nightly timer, now off). The owner's rules of 2026-12-12 put it in one place: the host, after each main move and nightly, coalescing, moving green, bisecting a red to a culprit and fixing forward.

## Decisions

### D1. Keep the gate's key, remove the command

`mix check` runs `gatehouse.run prepush`. The key `prepush` names the step list in every product's `.gatehouse.exs`, the verdict rows, the `lagrange-prepush` helper and `Gatehouse.PrepushGrant`. Renaming it is a separate whole-tree change; leaving it keeps every verdict reader working and keeps `gates/FR-1580` refusing the run to lanes. Two-way door.

### D2. One runner: `lagrange-green`, three triggers

The per-move trigger (`lagrange-check.path` on `lagrange-check-request`), the nightly timer and the filler's idle job all run `lagrange-green`. Its lock per mirror makes one proof per mirror at a time; its loop after each proof re-reads `main` and proves only the newest unjudged tip, so a burst of landings costs one more proof, not one each. A start that finds the lock held exits 0: the holder's loop picks up the new tip. A path trigger while the service runs is merged by systemd into the running job; the loop covers it.

### D3. Two records, one green

`lagrange-check` records the per-move proofs, `lagrange-green-full` the all-tier ones. A tip in `lagrange-green-full` counts as checked for the per-move kind (every tier includes the check); the reverse does not hold, so the nightly run still runs every tier on a tip the check passed. Either pass moves `green`.

### D4. A product without the alias

`lagrange-prepush` runs `mix check` when the clone's `mix.exs` holds a `check:` alias line, else `mix prepush`. The converge of 178 and the RESHER commit cannot land at the same instant; the fallback keeps both repositories proved in between, and keeps bisect probes of older commits possible. It reads one file and starts no `mix`.

### D5. Bisect on the failing steps and tests only

The red log names its red steps (`gatehouse: red STEP:`) and its failing test files (ExUnit's `path_test.exs:LINE` lines). The probe runs only those, in a worktree of the mirror kept per repository so `_build` and `deps` stay warm between probes. Binary search over the batch's first-parent commits, the tip excluded (it is known red), costs at most `ceil(log2(n))` probes. A probe that cannot run (deps fail) is red, which moves the search left: the culprit named is then the earliest suspect, never a commit outside the batch.

### D6. The culprit reaches the loop through the repair item

`Lagrange.Loop.MainRepair` already turns a red record into a fix-forward session. It reads `lagrange-green-culprit` for the same sha and names the culprit in the item and in the generated change, so the fix goes to the culprit's change without a second item kind.

### D7. Staging deploys green

The watch deploys `origin/green`; the stability rule is unchanged and no grade runs, so the staging grade's scratch worktree, process registry and backoff go.

## Forward review

### Related changes

- `stop-the-nightly-whole-proof-and-the-lock-refresh` (approved, `deployment/FR-295`): reconciled in the proposal; this change depends on it.
- `prove-main-whole-at-least-daily-on-a-busy-check-host` (draft, not on main): withdrawn into this change; `deployment/FR-2791` is not added.
- `fill-a-check-hosts-idle-capacity-at-low-weight` (`deployment/FR-1589`): its `prove` job is a third trigger of the same runner.
- `repair-a-red-main-by-itself` (`coding-loop/FR-2230`, `FR-2231`): the repair this change addresses to the culprit.
- `land-green-lanes-in-host-trains` (`coding-loop/FR-600`, draft): conflicts; green moves only on the host's check.

### Options

Two-way door: the check, its bisect and the loop's defaults are scripts and settings a later change can replace; the alias rename is undone by adding the alias back. Rejected: a new runner script beside `lagrange-green` (a second mechanism); renaming the gate key now (D1); bisecting with full proofs (hours per probe).

### Load and time budget

One check per burst of landings per repository, at `Nice=19`, in the prepush seats and slice (`deployment/FR-294`); a red adds at most `ceil(log2(batch))` probes of the failing files and steps.

### Complexity

One loop and one bisect in `lagrange-green`, one probe script, two units; the loop side mostly removes code.

### Resource bounds

The prepush seats bound the proofs; the probe runs at `nice 19` in one worktree per repository.

### Recursion and re-entry

The per-mirror lock; the loop ends when the newest tip is judged.

### Failure and degraded mode

A red check leaves green and opens the repair item (`coding-loop/FR-2230`); a check that never ends is `deadline, not a verdict` (`deployment/FR-2217`) and the next move proves again; `green:behind` (`coding-loop/FR-1648`) alerts when green stalls 24 h.

### Security and tenancy

No change.

### Public interface

`mix check` replaces `mix prepush`; `lagrange-green --all-tiers`; mirror files `lagrange-check-request`, `lagrange-check`, `lagrange-green-culprit`; units `lagrange-check.path` and `lagrange-check.service`.

### Observability

`lagrange-green` says each tip it proves, each probe and the culprit; the culprit file and the repair item name it.

### Second and third step

Rename the gate key and the helper (D1); move the orchestrator's host train off its landing prepush.
