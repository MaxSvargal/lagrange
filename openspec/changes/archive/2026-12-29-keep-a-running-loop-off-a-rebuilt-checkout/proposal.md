## Why

On the loop host, every `mix lagrange.loop run` of one product shares the
checkout `~/loops/lagrange` and its `_build/dev`. When that checkout moves
to a newer main and a new run compiles it, the runs already alive keep a
code path whose directory listing the VM cached at start, and load the
new beams lazily. On 2026-11-29 the runs of
`push-a-loop-landing-to-its-mirror` (15:05 UTC) and
`deliver-a-decided-answer-to-its-run` (15:25 UTC) crashed at landing with
`UndefinedFunctionError` for `Gatehouse.AtomicFile.write!/2` ("module is
not available") although `_build/dev/lib/gatehouse/ebin` held the beam:
a freshly loaded caller met a module the old VM could not see. The callee is
`packages/gatehouse/lib/gatehouse/atomic_file.ex:28`. Each such
crash costs a restart and, at landing, leaves the queue file unwritten.

## What Changes

- A loop run loads the code it starts with and keeps it: it never mixes
  modules compiled before and after a move of its checkout, either by
  loading every module of its applications at start or by running from a
  per-run copy of the build.
- A run that finds its checkout moved under it (pin or HEAD differs from
  what it started on) stops at the next safe point with the restart exit
  of `restart-the-watch-whoever-moves-its-checkout`, instead of crashing
  inside a landing.

## Impact

`packages/lagrange_loop/lib/lagrange/loop/` (run start and the landing
step) with their tests. Relates to `restart-the-watch-whoever-moves-its-checkout`
(coding-loop/FR-1940), which covers the watch only.
