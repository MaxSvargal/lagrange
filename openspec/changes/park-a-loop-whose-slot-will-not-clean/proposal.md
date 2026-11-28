## Why

The owner asked on 2026-11-24: "fix all loop bugs and stabilize it, take the proposals that stabilize it". The orchestrator reported that 33 of 38 Lagrange loops crashed between 2026-11-22 20:50 and 2026-11-23 12:15 with `Ash.Error.Invalid` "worktree: is invalid, Value: {1, \"warning: failed to remove packages/lagrange_host/priv/ansible/.collections/... Permission denied\"}".

The crash is one unchecked result on main 526adf831:

- `Lagrange.Loop.Slot.switch/3` cleans a warm slot with `git clean -q -ffdx -e deps/ -e _build/` (`packages/lagrange_loop/lib/lagrange/loop/slot.ex:162`). When git cannot remove a file it exits 1 with `warning: failed to remove PATH: Permission denied`, and `switch/3` returns `Git.run/3`'s `{:error, {1, OUTPUT}}` (`packages/lagrange_loop/lib/lagrange/loop/slot.ex:167`, `packages/lagrange_loop/lib/lagrange/loop/git.ex:21`).
- `Worktree.create/5` returns that error unchanged after giving the slot back (`packages/lagrange_loop/lib/lagrange/loop/worktree.ex:78-80`).
- `Runner.place/6` treats every result but `:ok` and `{:slot_timeout, _}` as `{:ok, slot}` and takes its second element as the path: `worktree = if created == :ok, do: worktree, else: elem(created, 1)` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:286`). The tuple `{1, OUTPUT}` then reaches `Ash.update!(loop, %{worktree: worktree}, action: :place)` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:293`), whose `:worktree` attribute is a string (`packages/lagrange_loop/lib/lagrange/loop/store/loop.ex:60`), and the loop process raises.
- Four more places reset and clean the worktree with the raising `Git.run!/3`, so the same refusal crashes a running loop instead of a starting one: `packages/lagrange_loop/lib/lagrange/loop/runner.ex:1789-1790`, `:2308-2309` (the hook-refused commit park of `coding-loop/FR-606`), `:2673-2674` and `:3350-3351`.

The files git could not remove are the collections the `ansible_lint` gate step installs into the checkout: `ops/scripts/ansible-lint.sh:17` makes `.collections.$$-$RANDOM` beside the playbook and removes it only on a clean exit of the script (`ops/scripts/ansible-lint.sh:19`). A turn or a check run under another account leaves them owned by that account. Who owns which files is the approved `run-loop-turns-as-the-worktree-owner-and-add-a-loop-operator` (`deployment/FR-1520` to `deployment/FR-1522`); this change does not repeat it. It makes the loop survive any slot it cannot clean, whoever left the files.

### Open changes matched

- `run-loop-turns-as-the-worktree-owner-and-add-a-loop-operator` (main, approved, 3 of 4 tasks ticked): removes the usual cause, files of a second account in a worktree. It does not touch `place/6`, so a file the runner cannot remove for any other reason (a read-only directory a tool made, a root-owned file) still crashes the loop.
- `free-finished-loops-and-report-gc-truthfully` (main, approved): `gc` prints `could not remove X: REASON`. That is `gc`'s removal, not a slot switch at a loop's start.
- `answer-in-a-slot-no-other-run-holds` (branch `draft/slot-branch-1123`): which slot an answer takes; it does not handle a failed switch.
- `prune-and-rebuild-stale-loop-slots` (main, approved, `coding-loop/FR-746`): a slot taken while its turn is alive stops the loop with a named error. Closest in spirit; it covers ownership of a slot, not a slot that cannot be cleaned.

## What Changes

- **`coding-loop/FR-825`: a slot that cannot be switched parks the loop, never crashes it.** `place/6` matches `{:error, reason}` from `Worktree.create/5`: the loop records a `slot_failed` event with the slot, the git step, its exit status and the first 20 lines of its output, ends `waiting`, and opens one inbox item for a person keyed by the slot, naming the files git could not remove. The slot is set aside with a `<slot>.unusable` file holding the same lines, so the next loop takes another slot; `gc` lists set-aside slots and removes the file once a `Slot.switch/3` of the slot succeeds. The reset and clean pairs of a running loop use `Git.run/3` and park the run with the same record instead of raising.

## Non-Goals

- Changing who owns files in a worktree (`deployment/FR-1520` to `deployment/FR-1522`).
- Changing where `ansible-lint.sh` installs its collections.
- Retrying a switch: a file the runner cannot remove stays so until a person or a converge acts.

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-825`, a slot that cannot be switched or cleaned parks the loop or run with the git output and sets the slot aside.

## Impact

- App: lagrange_loop.
- Code: `packages/lagrange_loop/lib/lagrange/loop/runner.ex` (`place/6` and its caller, the four reset and clean pairs), `packages/lagrange_loop/lib/lagrange/loop/slot.ex` (`wait/3` skips a set-aside slot), `packages/lagrange_loop/lib/lagrange/loop/gc.ex` (lists set-aside slots).
- Tests: new `packages/lagrange_loop/test/lagrange/loop/slot_switch_failure_test.exs`.
- Operator: an inbox item `slot_failed:<slot>` replaces the crash; answering it is fixing the named files, after which `gc` returns the slot to the pool.

## Consumers

- None in code: the change is inside the loop runner. Every product loop on a pooled host gets it with the next Lagrange pin.
