## Context

See proposal.md. The loop is the only writer of the local `main` in its
checkout. Every other landing reaches the mirror through the train.

## Evidence

- Database `lagrange_loop_dev1`, `events`, seq 20766 (2026-11-23
  11:59:54 UTC): change `bind-drawn-pages-to-the-generated-backend`, kind
  `landed`, data `{"merge": "717f32497...", "pushed": false}`. It is the
  only `landed` event since 2026-11-10.
- `items`, key `diverged:main`, opened 2026-11-23 15:42:19 UTC, not closed.
- Reflog of `main` in `~/loops/lagrange`: 717f32497 at 2026-11-23 14:59:53
  +0300 with an empty message, the mark of `git update-ref`; every entry
  before it in the last 12 is a fast-forward from `refs/remotes/origin/main`.
- Journal of `lagrange-loop-lagrange`: 14:59:55 "loop f2e83eb6 converged";
  15:02:40 the tick reads 717f32497; 18:42:19 the first "base main diverged
  from refs/remotes/origin/main".
- `~/loops/lagrange`: `origin` and `server` both name
  `/srv/git/lagrange.git`, a local path, so `coding-loop/FR-685` would allow
  the push.
- The service reads its row's env file; that file sets no push variable.

## Goals / Non-Goals

**Goals:** a landing of the loop is on the mirror when it is recorded, or
says at once why it is not.

**Non-Goals:** see proposal.md.

## Decisions

- **D1. The switch is an environment variable of the row.** `loop: [push:
  System.get_env("LAGRANGE_LOOP_PUSH") == "1"]`, as RESHER does. The same
  `.gatehouse.exs` is read on machines whose `origin` is not the mirror.
  *Alternative:* `push: true`. Rejected: there every landing would fail at
  the mirror check. *Alternative:* push by default when `origin` is a local
  path. Rejected: it changes every product.
- **D2. The check sits in `attempt/7`, after `follow/3`.** `follow/3` is
  also called by the watch's tick, where an ahead base is FR-595's item and
  no error.
- **D3. `:push` is the error kind.** The runner already parks on it with
  `push:<change>` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:818`).
- **D4. The loop pushes its landings to `main` directly.** Decided by the
  owner on 2026-11-25, in Russian, here transliterated because the text
  gate refuses Cyrillic: "Odobrit', pryamoy push" (English: "Approve,
  direct push").
  This is `coding-loop/FR-032`'s route, and its tree has a green prepush.
  The loop hands nothing to the train.

## Risks / Trade-offs

- [The push is turned on while 717f32497 is stranded] -> `depends_on` the
  guard of `coding-loop/FR-596`; FR-893 then stops the landing with its cause.
- [The loop's push races a train] -> the lease refuses it and the branch is
  graded on the new base, as `coding-loop/FR-032` says.

## Migration Plan

Land the guard, then this change, then set the row's `env` and converge.
Rollback: remove the variable from the row.

## Open Questions

None.
