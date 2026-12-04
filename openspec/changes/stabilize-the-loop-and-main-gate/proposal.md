## Why

Seven days of the loop host to 2026-11-10: 51 loops started, 1 converged,
27 refused (25 of them "base is red"), 8 orphaned. 34 of the last 40
proofs of `main` were red, from about 12 distinct defects, and the step
that failed took 1197 s to 8247 s each time. `main` is proved after it
moves, so one defect stays red until a fix lands, and every loop that
starts in between proves the red base again and refuses.

| Item | Tasks | Incidents it removes |
|---|---|---|
| Pre-merge proof: a landing proves its merged tree and pushes `main` and `green` together | 1.1, 1.2 | the ~12 defects that reached `main`, and the red proofs after each push (34 of 40) |
| Proof scope: Docker and role-converge tests, the repeat check and SiteCohost leave `prepush` | 2.1, 2.2 | the 1197-8247 s steps of the red proofs; Molecule and local-play flakes in the push proof |
| No base proof on a loop's start | 3.1 | 25 of 27 refusals ("base is red") and the per-start proofs |
| No proof after a push; one whole proof each night | 4.1 | the post-push proof queue (FR-262 retries, coalescing, the `proving` file) |
| `loop_host` tests converge once per module | 5.1 | the `loop_host_prepush_test` load flake |
| `test_integrity` stops counting assertions moved unchanged between test files | 6.1 | agent test splits that needed a person's commit (standing permission 8) |
| Each loop in its own unit; bounded waits exit 75 | 7.1, 7.2 | 8 loops orphaned by a watch restart; loops waiting forever on a slot or a gate |
| Loop clone fetches and detaches at `green` | 8.1 | the diverged clone that ran 56-commit-old code; the reconcile states of FR-253 |
| The mirror is the only remote of record and forwards to GitHub | 8.2 | `main` diverging between the mirror and GitHub through the dual `pushurl` |
| One hook source | 8.3 | `.githooks/` and `priv/githooks` drifting apart |
| Role tests never converge the real host | 8.4 | the 2026-11-09 test play that overwrote `dev1`'s green units |
| Fault-injection topology suite | 9.1, 9.2 | none directly; it holds the invariants the items above establish |

## What Changes

- **A landing proves before it pushes** (`coding-loop/FR-249`, `FR-251`,
  `FR-032`). `mix lagrange.land` runs one `mix prepush` on the merged tree,
  `--since origin/green` when `green` is the merge parent and whole
  otherwise, in place of `mix precommit` and `mix openspec.check`
  (`ops/lib/land.ex:94-95`), and prints one atomic push of that sha to
  `main` and `green` with leases. The loop's own landing pushes the same
  way. Green is the pushed sha; nothing proves `main` after a push.
- **`prepush` proves what a landing can break.** `integration_docker`
  leaves the gate lanes (`ops/tiers.exs`), role-converge tests get the
  `local_play` tier and run when `packages/lagrange_host/priv/**`
  changes, `package_repeat` moves to the lane's hand-back, and
  `SiteCohost` is quarantined. All run in the nightly whole proof
  (`testing/FR-009`, `FR-1188`, `deployment/FR-295`).
- **A loop starts without proving its base** (`coding-loop/FR-021`,
  `FR-261`). `Preflight`'s red-base check, `BaseProof` and the watch's
  prover hold are deleted (`coding-loop/FR-239` and `FR-260` removed).
  "Proven" means `origin/green` or an ancestor of it.
- **The mirror proves `main` once a night** (`deployment/FR-258`,
  `FR-295`). The post-push request, path unit, retry timer and since-green
  proof are deleted (`deployment/FR-262` removed). A red night marks Red
  main and holds nothing.
- **Loops outlive the watch** (`coding-loop/FR-262` new, `FR-012`,
  `FR-010`, `deployment/FR-284`). Each loop is a `systemd-run` unit; a wait
  for a turn slot, heavy-run slot or gate check ends at 60 minutes with
  exit 75 and the unit restarts it from its branch. The `on_wait_missing`
  event per wait is deleted.
- **The loop clone never writes a branch** (`deployment/FR-253`). The play
  fetches and checks out the mirror's `green` detached; the reconcile
  tasks of `roles/loop_host/tasks/repo.yml` (about lines 69-172) are
  deleted.
- **The mirror is the remote of record** (`deployment/FR-303` new): its
  `post-receive` forwards Lagrange to GitHub; RESHER has no forward.
- **One hook source** (`testing/FR-1190`): `.githooks/` is deleted,
  `commit-msg` moves to `packages/gatehouse/priv/githooks`, and a push to
  `main` reads the landing's recorded prepush pass.
- **Role tests never converge the host they run on**
  (`deployment/FR-304` new).
- **`test_integrity` stops counting moves** (`verification/FR-1002`): an
  assertion line moved unchanged to another test file of the diff is
  neither a weakening nor a rewrite; a changed assertion still is.
- **A fault-injection topology suite** (`testing/FR-1189` new), with a
  container variant in the nightly run.

Estimated net lines: about -1,600 (range -1,000 to -2,200); tasks 5.1 and
4.1 carry most of the deletion, task 9.1 most of the addition.

Gate freeze: no new gate step. The landing's `prepush` replaces its
`precommit` and `openspec.check`; `integration_docker`, `local_play` and
`package_repeat` move out of `prepush` to the nightly run, a tier or the
hand-back; the per-push proof is deleted. The `local_play` tag guard
extends the existing `ops/test/gates/local_play_test.exs` test.

### Supersedes

- `block-the-next-landing-on-a-red-full-run`, whole: with a pre-merge
  proof a red `main` cannot come from a landing, and a red night marks Red
  main without blocking a person's landing (the user rule).
- `slim-the-docker-tier`, its prepush-time groups (1, 5 and 17, and the
  `testing/FR-1093` wall budget inside `prepush`): Docker leaves
  `prepush`. Its Molecule cost work stays for the nightly run.
- `fix-three-load-and-selection-holes-found-on-1109`, group 1 (the
  `loop_host_prepush_test` flake): task 5.1 rewrites that file.
- `move-an-absorbed-loop-checkout-to-its-branch` (implemented): task 8.1
  deletes the reset it added with the rest of the reconcile.
- `write-the-green-request-in-place` and
  `retry-a-green-request-the-path-unit-missed` (implemented): task 4.1
  deletes the request machinery they built.

### Depends on

`prove-main-since-the-last-green` (`deployment/FR-295`,
`mix prepush --since`), `retry-a-green-request-the-path-unit-missed`
(the newest `deployment/FR-262`), `move-an-absorbed-loop-checkout-to-its-branch`
(the newest `deployment/FR-253`), `restart-a-loop-unit-onto-new-code`
(`deployment/FR-284`), `review-and-land-a-finished-change`
(`coding-loop/FR-032`, `FR-021`), `drive-a-loop-from-a-chat-within-limits`
(`coding-loop/FR-010`, `FR-012`) and `converge-a-loop-host-in-one-command`
(the Molecule `loop_host` scenario the nightly topology variant reuses).
`resume-a-loop-a-watch-restart-orphaned` (branch
`lane/loop-resume-orphans`) restarts orphaned and refused changes; this
change does not repeat it, and task 7.1 removes the cause of the orphans.

## Non-Goals

- Release directories (`releases/<sha>`) and `KillMode=mixed`: a loop in
  its own unit already survives a watch restart, and the checkout is
  always a `green` commit.
- Moving `mix lagrange.loop priority` and `approve` commits off the clone
  (see design, open questions).
- A new gate step, a blocking check on a red night, or a refusal of a
  person's push without `green`.
- RESHER's GitHub remote: forwarding RESHER stays a person's decision.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `FR-249`, `FR-251`, `FR-032`, `FR-021`, `FR-261`,
  `FR-012` and `FR-010` modified; `FR-262` added; `FR-239` and `FR-260`
  removed.
- `deployment`: `FR-253`, `FR-258`, `FR-295` and `FR-284` modified;
  `FR-303` and `FR-304` added; `FR-262` removed.
- `testing`: `FR-009` modified; `FR-1188`, `FR-1189` and `FR-1190`
  added; `FR-936` and `FR-1112` removed.
- `verification`: `FR-1002` modified.

## Impact

- `ops`: `lib/land.ex`, `tiers.exs`, `lib/gates.ex`, `lib/gates/runs.ex`,
  `test/gates/local_play_test.exs`, the pre-push hook tests.
- `gatehouse`: `source_rules/test_integrity.ex`, `priv/githooks`, the
  hand-back task.
- `lagrange_loop`: `Preflight`, `BaseProof` (deleted), `Watch`, `Runner`,
  `Inbox`, `TurnSlots`, `Gate`.
- `lagrange_host`: `LocalPlay`, the `loop_host` role (`repo.yml`,
  `lagrange-green`, `post-receive`, units), the `loop_host` tests.
- `.githooks/` deleted.
