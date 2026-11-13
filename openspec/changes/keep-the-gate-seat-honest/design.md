## Context

See proposal.md, Why. A seat is a bound loopback port; the kernel frees it
when the holder dies. The record beside it (`Records.write/2`) is written
once, so a reader cannot tell a working holder from a hung one.

## Decisions

- **D1. The record is rewritten by rename, at most every 15 seconds.** The
  holder adds `step` and `output_at` to the record. Output is observed where
  the run already reads its steps' output, so no step changes.
- **D2. The waiter's line is computed, not stored.** Silent minutes are the
  waiter's clock minus `output_at`. A holder that never refreshed (an older
  version) is shown with `step: unknown` and measured from `since`.
- **D3. Staleness is checked by the reader.** A record is stale when
  `ps -p pid` fails or a connect to its port is refused; the reader removes it
  and takes the seat if free. A permission error removing a host seat's record
  (`testing/FR-1231`) leaves it and names the port.
- **D4. One run per worktree through a marker.** The run id is
  `<worktree-hash>-<start-time>`; a marker `runs/<worktree-hash>` holds the id
  and pid, taken with `O_EXCL`. A live marker means join (wait for that run,
  same exit status) when the same gate and flags, else refuse with the pid.
- **D5. The log path is state, not caller input.** `runs/<worktree-hash>/<id>.log`
  under the state directory. Printed first and last. No flag picks the name.

## Risks

A refresh write every 15 seconds on a loaded disk: the write is small and a
missed refresh only makes the silence look longer.
