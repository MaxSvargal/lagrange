# SCR-003: a forward move of the pin leaves the settings hash of the old commit

Status: accepted
Covers: openspec/changes/pin-each-loops-inputs-at-its-start/tasks.md#2.2

Recommended: accept option A; `Loop.rebase` moves the settings hash with the commit, so D4's check holds after every forward move, and a hash that still differs leaves the run waiting with both hashes named.

<!-- Written by the agent that detected the problem (lane livefix6-1126, finding 7 of lane livefix5-1126). -->

Owner's standing order of 2026-11-25, quoted: "apply the recommended option of each open question as the owner's decision".

## Trigger

Signature: gap
Criterion: `coding-loop/FR-298`, `coding-loop/FR-298/S4`, design D3 and D4
Iterations affected: 1 (lane/livefix5-1126, finding 7, before task 2.2)
Cost to date on this criterion: $0.00

## Current text

`coding-loop/FR-298`:

> Resuming or answering a run SHALL
> load the loop's settings from the pinned commit. The pin SHALL move only
> forward, to the newest commit of the base the branch holds, whenever the
> runner's merge, a conflict merge a turn finished, or the landing's rebase
> brought one in, recorded as a `base_merged` event with the old and the
> new commit, before any check.

design.md D4:

> Answer and resume read `.gatehouse.exs` at `pin.commit` with `git show`
> into a temp file and load it through the existing `Config` loader; the
> hash is checked against `pin.config`.

## Why the loop cannot satisfy it

A loop's pin holds three values taken at one commit: `commit`, `lock` and
`config` (`packages/lagrange_loop/lib/lagrange/loop/inputs.ex:21`). A forward
move writes `commit` alone (`packages/lagrange_loop/lib/lagrange/loop/inputs.ex:47`,
the `rebase` action accepts only `:commit`,
`packages/lagrange_loop/lib/lagrange/loop/store/loop.ex:55`). The lock pin
catches up on its own: D3's lock check compares the worktree's `mix.lock` with
`pin.lock` before each check and calls `relock`. The settings have no such
check. They are read from the pinned commit, not the worktree.

So after a merge that brought in a base commit that changed `.gatehouse.exs`,
the hash of that file at `pin.commit` differs from `pin.config`. That is the
check D4 asks for, and D4 does not say what an answer does when it differs.
Task 2.2 cannot be built to a definite result for that case.

## Fault layer

Spec

## Proposed replacement

Option A (recommended): the settings hash moves with the commit. FR-298's
forward-move sentence gains

> ; the moved pin's settings hash SHALL be the hash of `.gatehouse.exs` at
> its new commit, and the `base_merged` event SHALL name both settings
> hashes when they differ

and its settings sentence becomes

> Resuming or answering a run SHALL load the loop's settings from the
> pinned commit; when their hash differs from the pinned one, it SHALL not
> load them, SHALL leave the run waiting and SHALL name both hashes.

D3: "calls `Loop.rebase` with it and the hash of `.gatehouse.exs` at it".
D4 gains the mismatch rule. After a forward move the hashes match by
construction, so a difference means the commit's file is not the one
pinned, for example after a rewritten history. Code: `rebase` accepts
`:config`, and `Inputs.forward/3` writes `Inputs.at/2`'s `config` with the
commit. No migration. Task 2.2 adds the check, and `coding-loop/FR-298/S2`'s
test asserts the moved hash after a merge that changes `.gatehouse.exs`.

Option B: keep `config` at the start's hash, and add a `config_commit`
attribute (the commit the settings were pinned at), which answers read. This
needs a migration. A loop would then check a tree that holds the newer base
with the settings of the older one.

Option C: on a difference, read the worktree's `.gatehouse.exs`, as for a
run with no `config`. This brings back the drift FR-298 removes: an answer
runs on settings no pin names.

## Behavior change?

**YES** under option A: the pin's `config` follows its commit, and a
mismatch leaves the run waiting instead of being unspecified.
**YES** under option B: a new attribute and its migration.
**YES** under option C: answers can run on unpinned settings.

## Blast radius

local
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] specs/coding-loop/spec.md (`coding-loop/FR-298`, the settings and forward-move sentences)
- [x] design.md (D3: `rebase` with the settings hash; D4: the mismatch)
- [x] tasks.md (2.2: the moved settings hash and its test)

## Alternatives considered

- Option B. Not recommended: a migration and a second commit to keep, for
  settings older than the tree the loop checks.
- Option C. Not recommended: it gives up the pin for settings, the input
  that picks the gates.

## Decision

By: person
Date: 2026-11-26
Rationale: option A, as recommended, decided by the orchestrator under the owner's standing order of 2026-11-25 ("apply the recommended option of each open question as the owner's decision"). `Loop.rebase` moves the settings hash with the commit; a hash that still differs leaves the run waiting with both hashes named.
