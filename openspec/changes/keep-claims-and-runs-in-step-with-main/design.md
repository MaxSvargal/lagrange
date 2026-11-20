## Context

See proposal.md, Why and Evidence. Today a claim is a ref
`refs/claims/<change>` on the claims remote (`Lagrange.Loop.Claims`,
`@lapse 3600` for a holder on the reader's host, `coding-loop/FR-241`);
`lapse-claims-without-a-heartbeat` adds a refresh and a `claim_lapse` on
every host (`coding-loop/FR-344`). The watch's start rule
(`Lagrange.Loop.Watch.decide/2`) sets `finished` when every task is
ticked and starts such a change once per base commit; the runner then
archives it and runs `st.config[:finish_gate]`, default `prepush`
(`Lagrange.Loop.Runner.graded/4`). Gatehouse ships `commit-msg`,
`pre-commit` and `pre-push` hooks and no `post-commit` or `post-merge`;
a product that keeps its own `core.hooksPath` (Axonn: `.githooks/`) is
left alone by `mix gatehouse.githooks`.

## Goals / Non-Goals

**Goals:** no person action is needed to drop a claim whose work landed or
stopped, to claim a change a person is working on, to skip a loop for an
archive, to stop a loop whose task closed elsewhere, or to catch a
dangling citation that reached `main` without a landing.

**Non-Goals:** see proposal.md.

## Decisions

1. **The idle lapse stays 6 hours, and every commit refreshes.**
   MEASURED 2026-11-20 on Lagrange `origin/main` (commits since 2026-11-01
   with `Change:` and `Task:` trailers, gaps between consecutive task
   commits of the same change, n = 765): p50 0.13 h, p75 0.42 h, p90
   2.5 h, p95 21.2 h, p99 84.9 h; 694 gaps (90.7%) are at most 3 h, 700
   at most 6 h, and only 6 fall between 3 h and 6 h. The curve's knee is
   3 h; above it the gaps are days (a change parked for a person), which
   a claim should not cover. Recommended `claim_lapse`: 6 h, twice the
   knee, which is FR-344's default, so this change keeps it and adds the
   refresh on each commit (Decision 3) so that the clock measures time
   since the last commit, as the gap asks. Alternative 3 h: rejected,
   it would drop the claim in the 6 gaps between 3 h and 6 h with no
   gain. Row in `docs/agents/measurements.md`.
2. **"Merged" is read from the claim's own `head`, not from the
   branch.** The ref records `head` at each refresh and `base` at the
   take; the watch tests `git merge-base --is-ancestor head main` on the
   mirror. This works for a local lane the watch's host cannot see, since
   the refresh carried its commit, and needs no branch name lookup.
   `head == base` (no commit yet) is never "merged" (S2), and a commit
   after a landing moves `head` off `main` (S3). Alternative: drop claims
   in the landing command; rejected, a person's fast-forward of local
   `main` and a push from another clone do not pass through it.
   Enforcement: `coding-loop/FR-611` S1 to S3 in
   `claims_lapse_merged_test.exs` over a temporary mirror.
3. **The automatic claim is a `post-commit` hook running a product
   command, plus the watch reading pushed branches.** The hook is local
   and immediate; it covers local `main` (holder `main@<host>`) and an
   unpushed lane. The pushed-branch reading covers a clone without the
   hook and a branch pushed from elsewhere. Both are needed; neither
   alone sees the other's case. The hook runs the command detached and
   exits 0, so a commit never waits on the claims remote (the product
   rule: tolerate and log); output goes to `gatehouse/claim.log`. Gatehouse
   stays generic: it knows a command from `.gatehouse.exs`
   `githooks: [claim: CMD]`, not the loop. `claim --auto` never takes
   from another holder; it reports a conflict once, since two people on
   one change is a person's question. Alternative: claim in
   `task_commit` only (FR-344 refreshes there); rejected, person commits
   on `main` do not use it. Enforcement: `coding-loop/FR-612` and
   `coding-loop/FR-613` scenarios.
4. **A product with its own hooks calls one command.** `mix
   gatehouse.githooks.hook post-commit|post-merge` holds the logic; the
   shipped hook files call it, and a product with its own hooks adds one
   line. Axonn adds `.githooks/post-commit` and `.githooks/post-merge`
   on its next upgrade (proposal.md, Consumers).
5. **An archive run instead of a code loop, with its own small gate.**
   An archive changes only `openspec/` files unless a product's archive
   steps (`coding-loop/FR-270`) write more. The run's `archive_gate`
   defaults to `openspec validate --strict` and `mix
   gatehouse.openspec.check`; every `finish_gate` step whose input key
   (`gates/FR-030`, reused by `testing/FR-1343`) the archive diff leaves
   unchanged counts as the base's pass, and any step whose key changed
   runs. Incident A's diff would have run no code step: the 1 h 40 min
   `prepush` becomes the OpenSpec checks (MEASURED 2026-11-20 on the Mac,
   Axonn `mix openspec.check` 44.0 s). The archive run takes no coder
   slot and at most one runs per repository, so it never queues behind
   code loops nor crowds them. Alternative: keep the code loop and pass
   `--base` to a cheaper prepush (`spend-the-prepush-on-what-changed`);
   rejected, the loop still takes a slot and the prepush still builds.
   Enforcement: `coding-loop/FR-269` S6 and S7.
6. **A task closed on the base stops the loop at once; the work is
   kept.** Finishing a task the base already holds wastes a coder run
   and produces a conflict at landing. The stop is FR-395's stop with
   `--by watch --reason superseded --release`, so no new teardown path
   exists. The next start merges the stopped branch, so task commits the
   base lacks survive (S2); a conflict parks with an ask as FR-042 does.
   The stop is not a person's intervention, so the autonomy count of
   `coding-loop/FR-275` stays honest. Alternative: let the runner skip
   the task at its next boundary (FR-042); rejected, the current task
   is the waste. Enforcement: `coding-loop/FR-614`.
7. **The citation check moves into the commit gate on changed files and
   runs after a merge that moved `main`.** Axonn's `docs.refs` ran only
   in its `openspec.check` gate (prepush and `pre-push`), and the
   offending commits reached local `main` by fast-forward, which runs no
   hook, and were never pushed. The commit gate catches the id where it
   is written; the `post-merge` check catches a tree assembled by merges
   outside the landing command. A red result is a `cite` verdict in
   `Gatehouse.Verdicts`, so the existing refusal of a commit on top of a
   red verdict applies, and a fix clears it. Ids held only by an upstream
   open change do not resolve (FR-298 already says a living spec holds
   them); resolving them would let a draft's renumbering break `main`.
   Alternative: a `reference-transaction` hook that aborts the
   fast-forward itself; rejected, that hook runs on every ref update
   (fetches and the loop's own refs included), so a whole-tree scan there
   would slow every git command, and a refused merge in a person's
   terminal is a worse experience than a verdict and a message.
   Enforcement: `testing/FR-1427`, `testing/FR-1428`.

8. **The watch reads "finished" from the mirror's `main`, not from its
   base.** The server loops follow `green` so that a run starts from a
   proved tree; that is right for code and wrong for deciding what is
   done. Reading tasks and the archive state from `main` costs one more
   `git show` per change per tick on a ref the watch already fetches.
   The archive run still waits for `green` to hold the finishing commit,
   so it never archives from a tree the loops cannot start from.
   `base_lag_max` defaults to 3 hours: the longest green prepush hold
   measured on dev1 was 79 min and the longest red 254 min
   (MEASURED 2026-11-20, `docs/agents/measurements.md`, "From the bound of
   a heavy seat holder"), so a lag past 3 hours means two proofs in a row
   did not move `green`, which a person should hear about. Enforcement:
   `coding-loop/FR-615`.
9. **The mirror refuses `main` alone unless the landing marks it, and
   does not move `green` itself.** The orchestrator asked for either a
   refusal or a landing that moves both. Moving both always contradicts
   the approved `coding-loop/FR-600` (`land-green-lanes-in-host-trains`):
   `green` moves only on a prepush of the exact tree. So the landing
   command, the one place that knows whether its tree was proved, sends
   both refs when it was and `-o lagrange-green=pending` when it was not;
   the mirror's `pre-receive` refuses any other push of `main` alone,
   which is the hand push that left `green` 50 commits behind. The
   option is visible in the command, so a person who passes it by hand
   does so on purpose. Alternative: a `post-receive` that moves `green`
   to `main`; rejected, it moves `green` on an unproved tree.
   Enforcement: `deployment/FR-453`.

10. **Dependencies are checked before every task run, by the existing
    met rule.** On dev1 the loop ran `rebuild-the-gates-on-one-check-kernel`
    task 4.1 three times (runs `f558cbf8`, `ade2a041`, `063df23c`), each
    parked "the work it builds on hasn't landed", while its
    `depends_on` (`fold-the-gate-changes-and-enforce-the-stated-rules`, 5
    open tasks; `declare-gatehouse-settings-in-one-schema`, 9 open) were
    unfinished; the same-ask hold stopped it after the third. The watch's
    start rule (`coding-loop/FR-015`) already reads `depends_on`; a check
    in the runner covers every other way a loop starts. The orchestrator
    asked to refuse a change whose dependencies are not archived or fully
    ticked; that is stricter than the approved `verification/FR-1293`
    (met by landed anchors) and `coding-loop/FR-558` (startable on a
    queued dependency), so this change keeps their rule and enforces it
    at the runner. Alternative: the stricter rule; rejected, it would undo
    two approved requirements and stall dependants that cite only landed
    parts.
11. **The groups of `tasks.md` are ordered unless a marker says
    otherwise.** `rebuild-the-gates-on-one-check-kernel` writes its waves
    as `## N.` groups ("Wave 0 - the seam (1.1 first ...)") with no
    `{after:}` markers, and `coding-loop/FR-348` made 4.1 ready because it
    shares no path with groups 1 to 3. A group edge for unmarked tasks
    follows what the author wrote; a task that can run earlier says so
    with `{after: ...}`, which most recent changes already carry (147
    `{after:}` markers in open changes). Alternative: parse "first" and
    "in parallel" from headings; rejected, prose is not a contract.

## Risks / Trade-offs

- A branch named on the mirror for a long-lived experiment that touches a
  `tasks.md` holds that change for up to `claim_lapse` after its last
  commit. Mitigation: `release --force` (FR-391) still drops it, and the
  watch lists it in `status` with `pushed`.
- The `post-merge` check costs a whole-tree citation scan per merge onto
  `main` that has no pass, detached. Merges by the landing command skip it.

## Migration Plan

Claim refs without `head` and `base` keep FR-344's rules until their next
refresh writes both. Products get the hooks on `mix lagrange.upgrade`;
until a product names `githooks: [claim: ...]` the `post-commit` hook does
nothing.

## Open Questions

None. Each was resolved at its recommendation: the lapse stays 6 h
(Decision 1), "merged" is read from the claim's `head` (Decision 2), both
the hook and the pushed-branch reading (Decision 3), an archive run with
its own gate (Decision 5), stop at once and keep the work (Decision 6),
a verdict rather than a refused merge (Decision 7), finished work read
from `main` with a 3-hour lag alarm (Decision 8), and a refusal of an
unmarked `main` push rather than a `green` that moves without a proof
(Decision 9), the existing met rule enforced at the runner (Decision 10),
and ordered groups for unmarked tasks (Decision 11).
