## Context

See proposal.md, Why. `Worktree.restore/2` is `cherry-pick --no-commit REF`
then `reset -q` (`packages/lagrange_loop/lib/lagrange/loop/worktree.ex:259`).
`Worktree.keep/2` ends with `clean -fd`, so a file untracked at restore time
was written after the keep: by a later task's session in the same worktree
(stream worktrees are shared), or by a crashed turn. Two callers: the answer
path `restore_kept/4` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1137`, a refusal there parks the run again
with a `restore ...` reason) and the overflow continue path (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2607`,
`:ok =` crashes the run on a refusal).

## Goals / Non-Goals

**Goals:** a restore never fails because of an untracked file; the person
or orchestrator sees what was moved and can find it.

**Non-Goals:** resolving tracked-file conflicts; keeping the moved files
forever.

## Decisions

- **D1. Decide before the cherry-pick, with git, not guesses.** The paths the
  ref adds are `git diff --name-only --diff-filter=A REF^ REF` (a kept ref is
  one commit on the head it was kept from). Of them, those in `git ls-files
  --others --exclude-standard` are the leftovers. Ignored files are not
  listed, so an ignored build output is not touched. *Alternative:* try the
  cherry-pick and parse git's refusal. Rejected: the message is localised
  text, and it names only the first file.
- **D2. Identical is removed, different is moved.** A leftover whose blob
  equals the ref's (`git hash-object PATH` against `git rev-parse REF:PATH`)
  is deleted, since the restore writes the same bytes. Otherwise it is moved
  with `File.rename` (falling back to copy and remove across devices) to
  `<kept dir>/<run id>/<relative path>`.
- **D3. The kept directory is `leftovers/` under the host profile's root**,
  beside `turns/` and `gates/` (`HostProfile` gains `leftovers_dir/1`). A
  second move of the same path in one run gets a numeric suffix, never
  overwrites an earlier one.
- **D4. Moves are reported where people look.** `restore/2` returns
  `{:ok, moved}` with `[%{path, action: :moved | :removed, to}]`; the
  runner records one `leftovers_moved` event per restore with that list and
  the run's status line shows "moved aside N file(s): PATH -> DIR". The
  return shape change keeps `:ok` for no leftovers, so the overflow caller
  matches both.
- **D5. A failed move is the only refusal.** If a rename or removal fails,
  the restore stops before the cherry-pick, restores nothing, and returns
  `{:error, "move PATH aside: REASON"}`: the answer exits 1, as it does for
  any restore error today. The files already moved stay where they went and
  are named in the error.

## Edge cases

- **A leftover directory:** only files are listed (`ls-files --others`
  lists files); an emptied directory is left, git does not mind.
- **No ref (rewrite or base source):** nothing is restored, nothing moved.
- **A conflict of tracked files after the move:** unchanged, goes to the
  answer's turn; the moved files are already reported.
- **Path outside the worktree:** paths come from git, so a `..` cannot
  occur; the move still checks the expanded path stays under the worktree.
- **Host reboot between move and cherry-pick:** the files sit in the kept
  directory and the worktree is clean; the next answer finds no leftover.

## Reuse record

- `Lagrange.Loop.Git.run/3` for every git call.
- `Lagrange.Loop.HostProfile` directories (`turns_dir/1`, `gates_dir/1`) as
  the pattern for `leftovers_dir/1`.
- `Runner.record/4` events and the status line of `Lagrange.Loop.Status`.
- `Worktree.restore/2` stays the single restore; both callers use it.

## Risks / Trade-offs

- [A moved file was work someone wanted] -> it is moved, not deleted, and
  named in the run log and status; only byte-identical copies are removed.
- [The kept directory grows] -> files are small and per run; the reaper of
  a run's state already clears per-run directories on its schedule, and a
  finding is raised if it does not.
