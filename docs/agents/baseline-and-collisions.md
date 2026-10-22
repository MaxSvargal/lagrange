# Baselines and collisions

Two sessions can be in the same files at the same time. This repo runs changes in
`.claude/worktrees/`, one checkout per in-flight change, so that is not an
accident of process — it is the design. What follows are the two rules that keep
concurrent work from being done twice, and the incident that produced them.

## The incident, because the rule is only credible with it

MEASURED 2026-09-01. `studio-chat-and-canvas-fidelity` ended its run with ten
failing tests across three files — `studio_design_brief_test.exs`,
`studio_breadth_path_test.exs`, `studio_code_view_test.exs`. All ten failed on
the same assertion:

```
code: assert_receive {:design_request, _page_set, _reference_input, opts}
Assertion failed, no matching message after 100ms
```

The cause was real and had nothing to do with that change:
`give-the-designer-a-reference` had made a submit park its brief and wait for
the reference-assembly worker, so a test that submitted and asserted
immediately was asserting on a request not yet made.

To prove the failures predated the change, the session built a throwaway worktree
at its own **merge-base** and re-ran the three files there. They failed, which
looked like proof. It was not. `main` was already one commit ahead —
`59d90b3`, "Search until a reference is found, then say what went wrong" — and
that commit had fixed all three files, through
`AxonnWeb.TestSupport.ReferenceReady`, in the same way and with better prose.

The session then wrote the same patch a second time. Cost: the duplicate work,
a three-file merge conflict, a re-format, and a second full verification pass.

## Rule 1 — baseline against `main`, never against the merge-base

A merge-base is where your branch left; it says nothing about where the trunk
went. Before starting work, and again before calling any failure pre-existing:

```bash
git fetch && git log --oneline HEAD..main
```

Non-empty output means merge before you conclude anything. A baseline measured on
a stale commit answers "did I break this?" and cannot answer "has this already
been fixed?" — which is the question that matters when several changes are open.

The two are not interchangeable, and the second is the one that prevents
duplicate work.

## Rule 2 — an out-of-scope failure belongs to the change that owns it

Report it; do not fold a fix for it into the change you are running. `tasks.md`
for `studio-chat-and-canvas-fidelity` said so in writing, in the task that
uncovered the failures: (unenforced)

> Run `mix test --exclude integration_docker` in `apps/axonn_web` and in
> `apps/axonn`, and **report any failure that predates this change rather than
> folding a fix for it into these tasks.**

The reasoning is not tidiness. A failure caused by another in-flight change is
being fixed by that change, in its own worktree, right now — so fixing it here
produces two patches for one defect, and the collision surfaces as a merge
conflict rather than as a decision anyone made.

"The suite has to be green before I can say anything else is" is the tempting
counter-argument, and it is answered by saying which failures are foreign and
what owns them. A report is green enough.

## Finding the owner before you start

`openspec/changes/` holds every in-flight change. A change's state lives in its
`.openspec.yaml` (`status`, `blast_radius`, `autonomy` — see
[triage-labels.md](triage-labels.md)), and `status: in-progress` means someone is
in those files now:

```bash
grep -l 'status: in-progress' openspec/changes/*/.openspec.yaml
```

Then read that change's `proposal.md` for the files and capabilities it claims.
Overlap is not a bar to starting — it is a reason to merge `main` more often and
to leave the overlapping failure to its owner under Rule 2.

⚠️ A change with no `status` is invisible to that grep, which is how thirteen
open changes came to have no discoverable state at all. Backfilled 2026-09-01;
keep it filled in, and set `status: in-progress` when you start rather than when
you finish.

## Ceilings and baselines do not collide

Concurrent branches raise and lower the same bookkeeping files, so these
merge by row key, not as text (`Gatehouse.Bookkeeping`, run by
`ops/scripts/bookkeeping_merge.exs`,
registered by `mix setup`; [gates.md](gates.md)). Two branches that touch
different rows of `studio-surface.ceiling` merge cleanly, and a ceiling row
both changed takes the lower value of each field. A conflict in
`ops/baselines/domain_graph.tsv` means both branches moved the same edge;
the marker names the command that re-measures it on the merged tree. Run
it there and keep its output, rather than pick a side. Gettext catalogues
carry no line numbers and sort by msgid, so two branches that each add a
string merge as text without a conflict.

If a ceiling or baseline still conflicts as plain text, this clone has not
registered the driver: run `mix setup`.

## What is enforced, and what is only written down

Rule 1 and Rule 2 are delivered into every apply prompt through
`operations.apply.guidance` in `openspec/config.yaml`, which is the only project
text OpenSpec injects. Nothing checks them mechanically. That is deliberate: a
gate that ran `git log HEAD..main` could tell you the trunk moved, but not
whether the thing you are about to fix is the thing it moved for.
