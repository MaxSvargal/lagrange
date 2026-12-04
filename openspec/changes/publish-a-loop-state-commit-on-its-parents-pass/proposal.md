## Why

On 2026-12-04 every `mix lagrange.loop priority` on the Lagrange loop host
(217) was refused twice. First the commit gate went red in the command's
temporary worktree, which has no deps (fixed by hotfix 169d9674ce: such a
gate is unjudged). Then the publish step (`coding-loop/FR-802`,
`packages/lagrange_loop/lib/lagrange/loop/priority.ex:98-116`) pushed the
commit to the mirror's `main`, and the pre-push hook
(`packages/gatehouse/priv/githooks/pre-push:13-32`) refused it: "prepush has
no recorded pass" on that sha. A priority commit always makes a new tree, so
no prepush pass can stand on it unless someone runs a whole prepush for one
metadata line. The orchestrator's priorities for five watch-health changes
had to ride a train's prepush instead.

Approved `judge-a-priority-commit-by-its-metadata-alone`
(`coding-loop/FR-791`) settles the same question at commit time: a tree that
differs from HEAD only in loop-state keys of open changes needs no product
gate. The push to trunk asks the same question one step later and answers it
the other way.

## What Changes

- The pre-push check of a push to trunk accepts a head that has no recorded
  prepush pass when its first parent is the remote trunk's current tip and
  the head's tree differs from that parent's tree only as FR-791 defines a
  loop-state tree (`priority`, `hold`, `hold_by` in `.openspec.yaml` of open
  changes, every other key unchanged). The remote tip already passed the
  gate to get there. It prints `loop state only: <changes>` and goes on.
- Anything else, a stacked series of such commits included, keeps needing
  the recorded pass.

## Non-Goals

- Bypassing the hook (`--no-verify`) in the priority command: tried and
  reverted, it breaks `coding-loop/FR-055/S3`.
- Moving priority out of git: `hold-a-change-from-its-spec-file` and
  `serve-the-loop-to-the-orchestrator-from-its-host` stay as they are.

## Decision

This narrows a trunk guard (a push without a prepush pass), which grant 13
does not cover. The person approved it in chat on 2026-12-04 (answer "Yes,
approve" to "Approve the draft letting a priority-only commit reach main on
its parent's prepush pass?").
