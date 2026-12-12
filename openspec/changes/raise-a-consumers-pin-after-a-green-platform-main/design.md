## Context

A consumer pins a git dependency twice: the `ref:` in its root `mix.exs`
and the dependency's line in `mix.lock`. For Lagrange the `mix.exs` entry
is `{:lagrange, lagrange_source(git: URL, ref: REF)}` (`platform/FR-271`);
for `ash_sdui` in RESHER it is a literal `{:ash_sdui, git: URL, ref: SHA}`.
On a loop host both URLs resolve to the host's mirrors through the
`git_insteadof` rewrite (`deployment/FR-302`).

What exists today, on Lagrange `main` 73c149197:

- `mix lagrange.upgrade REF` (`packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex`)
  moves a Lagrange pin, refreshes the lock (`platform/FR-105`), runs the
  upgraders of the new ref's task (`platform/FR-130`), syncs the usage
  rules, runs `precommit` and writes a commit message file. It does not
  commit. On a failure after the hand-off it puts `mix.exs`, `mix.lock` and
  `deps/lagrange` back (`platform/FR-130/S2`). With `--json` its steps are
  one list from `pin` to `message`. It refuses a ref the pin's remote does
  not hold (`platform/FR-272`).
- The mirror's `green` moves only after a full proof of `main`
  (`deployment/FR-258`, `deployment/FR-262`, `files/lagrange-green` of the
  `loop_host` role).
- The watch (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:73`)
  holds a tick whose base pins other Lagrange code than it runs, fetches
  and restarts on the new pin (`coding-loop/FR-319`, `Lagrange.Loop.Pin`),
  and does the same for a moved lock (`coding-loop/FR-569`). It reacts to a
  pin that already landed; nothing proposes one.
- The host train (`coding-loop/FR-599`, approved, not built) enqueues a
  branch pushed to the mirror under `land: [intake: PREFIX]`, named after
  the branch when its commit has no `Change:` trailer, lands it with the
  consumer's prepush and opens an inbox item when it is returned.
- A landing's base is judged against the mirror (`testing/FR-1234`,
  `coding-loop/FR-268`), and a pass proven on the host is imported by tree
  (`testing/FR-1111`, `testing/FR-1211`). The raise lane hands its branch
  to that machinery and adds nothing to it.
- The estate (`declare-the-estate-and-check-every-connection`, drafted in
  parallel, `deployment/FR-491`) names each consumer's pins as
  `pins: [DEP: [raise: :after_green_main]]` or `[raise: :manual]`, read
  by `Gatehouse.Estate` in gatehouse, which lagrange_loop already depends
  on, from the host copy `/etc/lagrange/platform.exs` on a loop host
  (`deployment/FR-492`, `deployment/FR-459`). Its `pin:` check row
  reports the lag of every pin from the workstation (`deployment/FR-462`).

## Measurements

Read on 2026-11-20 with `git rev-list --count` in the Lagrange checkout,
after a fetch of the dev server mirror:

| Consumer | Pin | Behind `main` 73c149197 | Behind mirror `green` a3afd98a1 |
|---|---|---|---|
| RESHER | `80f15b1a8` (2026-11-17) | 855 | 853 |
| Reelsberry | `11d45d79` | 2541 | not read |
| Axonn | `branch: "main"` | not a commit | not a commit |
| host repository | `deps/lagrange` at `8369bcc8e3`, no lock line | 28 | not read |

`green` was 2 commits behind `main`. No timing is claimed: the cost of a
raise is one consumer precommit, already recorded per product.

## Decisions

### D1. The consumer's watch pulls; nothing pushes into a consumer

Each consumer's watch reads its own pins' targets at each tick and starts
its own raise (`coding-loop/FR-625`). The raise runs as the consumer's loop
owner, in the consumer's worktree root, with the consumer's gate.

Rejected:

- A steward action on Lagrange's `green-full` verdict row. The steward
  reads only its own repository's rows (`Lagrange.Loop.Steward.pass/1`),
  so Lagrange's steward would have to act in other repositories, and the
  steward does not yet run for RESHER at all (analysis failure 1).
- A step in `lagrange-green` that writes a request per consumer. It would
  make a shell script in the platform's mirror know its consumers, which
  the platform may not name, and cross accounts.
- Folding it into the weekly refresh (`coding-loop/FR-604`). A week is too
  slow for a pin that `green` moves several times a day, and the refresh
  never edits `mix.exs`.

### D2. One lane, four named steps, Lagrange through its own upgrade

`Lagrange.Loop.PinRaise` cuts `lane/pin-DEP-SHORT` from the base tip
(`Gatehouse.Base.ref/1`), as `mix gatehouse.lane.new` does, and runs
`raise`, `deps.get`, `precommit`, `hand`. For `lagrange` the first three
are `mix lagrange.upgrade SHA --json` in the lane: its own `deps.get` and
`precommit` steps are reported under their names and not run twice, and its
upgraders run between them. For any other git dependency, `raise` rewrites
the one `ref:` value of the dependency's entry in the root `mix.exs` and
runs `mix deps.update DEP`, then `mix deps.get` and the consumer's
`precommit` run as separate steps. The commit message is the upgrade's
message file for Lagrange, else one subject line, plus the trailer
`Pin-Raise: DEP OLD..SHA`.

Rejected: editing `mix.lock` alone. A `ref:` in `mix.exs` that disagrees
with the lock fails `deps.get` in every fresh worktree ("lock mismatch",
analysis C5), which is the failure the two places exist to avoid.

### D3. Hand-off: the intake prefix, else the local queue

A green lane is pushed to the consumer's mirror as `PREFIXpin-DEP-SHORT`
when the consumer's `land: [intake: PREFIX]` is set, where the host's
watch enqueues it by its branch name (`coding-loop/FR-599`); otherwise it
is enqueued in the checkout's land queue with `mix gatehouse.land enqueue`.
Pushing a lane branch to a dev server mirror is within standing
permission 6 for the loops. The raise never pushes `main` and never lands.

### D4. The target is the dependency's green, else its main

The target of a dependency is the commit of `green` on its mirror. A
mirror with no `green` has no proof of its own, and its `main` moves only
by a person's push (`ash_sdui`: standing permission 10); the target is then
its `main`, and the consumer's precommit is the proof. The watch reads the
target with one `git ls-remote URL refs/heads/green refs/heads/main` per
dependency and tick, through the same URL rewrite as `deps.get`.

Rejected: raising to Lagrange `main`. `main` may be red until the host
proves it, and standing permission 4 says loops take `green` only.

The mirror is the dependency's internal mirror the estate names (on the
dev server `/srv/git`, remote `dev1`), decided by the owner on 2026-12-02;
a pin URL on a public host such as GitHub is moved to it by the raise
(`platform/FR-317/S7`). Rejected: reading the target from the pin URL's
host. GitHub `main` lagged the internal mirror by 323 commits on
2026-12-02, so no target moved and landed fixes stayed undelivered.

### D5. One red raise, one item; the same target is not retried

A red raise keeps one inbox item keyed `pin-raise:DEP`, rewritten with the
newest target and step, and the watch does not start the same target again
(`coding-loop/FR-625/S2`). A newer target is tried at once, since a fix in
the dependency is the usual way out. A green raise closes the item.

### D6. Lag is reported where the loop's state is read

`mix lagrange.loop status` gains one line per declared pin with the count
of commits behind the target, read from the last fetch the watch made
(`coding-loop/FR-626`). The estate's `pin:` check row is the workstation's
view; this is the host's, in the status the orchestrator already reads.

## Thresholds

- One fetch of `ls-remote` per pinned git dependency per watch tick.
- At most one raise unit per dependency and consumer at a time.

## Prior Art

- `mix lagrange.upgrade` (`platform/FR-075`, `platform/FR-130`): the whole
  Lagrange half of the `raise` step, used as is.
- Dependabot and Renovate: one pull request per dependency move, closed
  and replaced by a newer one. D5 keeps one item per dependency the same
  way.
- `coding-loop/FR-604` (weekly lock refresh): one lane per repository with
  one inbox item for a red one. D3 and D5 follow its shape.

## Reuse Record

- `mix lagrange.upgrade`, `mix gatehouse.lane.new`'s worktree cut,
  `mix gatehouse.land enqueue`, `Lagrange.Loop.Inbox` keyed items, and the
  watch's unit starter of the lander (`coding-loop/FR-598`): reused.
- `Lagrange.Loop.Pin.of/1` reads only the Lagrange lock line; it is
  generalised to read any git dependency's line, not copied.
- Searched and not reused: `LagrangeHost.LoopPins` (tool pins in
  `mise.toml`, not git dependencies).

## Enforcement

- `test/lagrange/loop/pin_raise_test.exs` in lagrange_loop grades
  `platform/FR-317` with bare fixture repositories, a stub precommit and a
  fixture framework for S6.
- `test/lagrange/loop/watch_pin_raise_test.exs` grades
  `coding-loop/FR-625` and `coding-loop/FR-626` with a stub unit starter.
- The tests of `coding-loop/FR-319` and `coding-loop/FR-569` stay
  unchanged and green: a handed lane that lands moves the pin through them.

## Risks

- A raise that lands while a loop of the consumer runs on the old pin:
  the watch's restart of `coding-loop/FR-319` already covers it.
- Many `green` moves in a day give many raise lanes. Each replaces the
  last only after it ends; the train lands them in order, and a landed
  raise makes the older handed ones no-ops. Bounded by D5 and by one raise
  at a time.
- A loop host without the estate's host copy reads no raise mode; the
  watch then raises nothing and `status` prints no pin line, as for a
  repository the estate does not declare.
- An upgrader that edits code in a large consumer makes the raise's diff
  more than `mix.exs` and `mix.lock`. That is the purpose of upgraders;
  S1's "only `mix.exs` and `mix.lock`" holds for a fixture with none.

## Open Questions

1. The approved `pin-products-to-a-stable-release-tag` says a product pins
   only a `stable-*` tag, and its task 2.1 makes a product's precommit
   refuse any other pin on `main`. A raise to a `green` commit would then
   be refused by the consumer's own precommit. Options: (a) a commit that
   is `green`, or an ancestor of it, on the platform's mirror counts as
   proved, and task 2.1 accepts it beside a tag; (b) the raise targets the
   newest `stable-*` tag at or below `green`, and tags are cut at each
   `green`; (c) keep tags only, and raise only when a tag is cut.
   Recommended: (a). `green` is the proof the tag asked for (a prepush on
   the exact tree), standing permission 4 makes `green` the source for
   loops and tags alike, and the raise lane's precommit in each consumer is
   the per-product half of the canary. Needs an SCR to that change's task
   2.1 at approval.
   Answered by the orchestrator on the owner's behalf under standing
   grant 13, 2026-12-03: (a); `pin-products-to-a-stable-release-tag`
   SCR-002 carries it to that change's task 2.1.
2. The raise mode's name. The brief named the modes `auto` and `manual`;
   the estate draft names them `:after_green_main` and `:manual`
   (`deployment/FR-491`). This change reads the estate's names and
   defines none. Options: (a) keep `:after_green_main`, which says what
   triggers the raise; (b) ask the estate change to rename it `:auto`.
   Recommended: (a). D4 raises a dependency without `green` to its `main`,
   so the name is slightly narrow for `ash_sdui`; the estate change may
   rename it before approval, and this change follows by one word.
   Superseded for the platform pin by the owner, 2026-12-12: the estate adds `after_main` beside
   `after_green_main` and `manual`; `after_main` follows `main` on every move and is gated by compile alone
   (`coding-loop/FR-10014`). `after_green_main` keeps its meaning for a consumer that wants the proof first.
3. Should a consumer with no watch (a workstation-only checkout) be raised
   by the orchestrator with the same command? Recommended: yes, by hand
   with `mix lagrange.loop raise DEP`; no scheduler for it in this change.
4. Should `ash_sdui` get a proof of its own (a `prepush: true` row, hence
   a `green`) before its pins are `after_green_main`? Recommended: not required; D4's
   fallback to `main` is safe because only a person pushes there, and the
   consumer's precommit gates the raise. Revisit if a raise of `ash_sdui`
   goes red twice in a week.
