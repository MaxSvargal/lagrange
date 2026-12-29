Recommended: yes, after the deploy run the dry run, then the removal, on each host account
Blast-radius: contained
Command: mix lagrange.loop gc --rehearsals --dry-run && mix lagrange.loop gc --rehearsals

# Remove the rows rehearsals left in each host's loop database

Task 4.1 of tasks.md. On 2026-11-13 `lagrange_loop_dev1` held 118 task runs
of `/tmp/lagrange-rehearsal-<n>/product`, 3 of them `waiting`. Run the
command in the loop's checkout of each account, once the release holding
`coding-loop/FR-379` is deployed. The dry run prints the counts first; the
removal keeps the rows of any scratch directory that still exists.

## Decision

Decided by the orchestrator on the owner's behalf under standing grant 13, 2026-12-03: yes, as recommended: after the deploy, run the dry run and then the removal on each host account. Reason: the rows are rehearsal leftovers, and the dry run shows them before any is removed. The run on each host stays with a person.
