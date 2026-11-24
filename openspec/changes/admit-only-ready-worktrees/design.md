## Context

A gate run that fails before its first test has spent a seat wait (median 1974 s) for nothing. The three causes are all readable from the worktree before queueing.

## Decisions

- The readiness check runs on the submitting host before the queue ticket is made, so a not-ready tree never holds a ticket.
- Not ready for a fixable cause (dependencies not fetched) is fixed and rechecked once; any other cause refuses with the cause named.
- Run directories are removed by the gate run that made them when it ends green; a red run keeps its directory, so the "full log at" paths its suite printed stay readable for the verdict, the hand-back and `testing/FR-1025`; a sweep removes orphans older than 24 hours (SCR-001).
