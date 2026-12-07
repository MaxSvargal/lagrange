Recommended: none
Blast-radius: coupled
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# In the dev server's host repository, after Q1 is answered and 1.1 to 1.3 land: rename `lagrange_loop_group` to `loopers`, run `mix host.converge --check`, review the mirror group change with the person, converge, and check that `dev1` and `dev2` still push to `/srv/git/resher.git`. {no-behavior: a recorded run on a real host; the logic is graded by 1.1}

Task 2.1 of tasks.md.

## Decision

Decided by the orchestrator on the owner's behalf under standing grant 13, 2026-12-03: Q1 of the design is answered (a), RESHER's loop runs as `dev1` (patch `lgasks-1203-host-a-second-product-with-its-own-loop-and-deploy.patch`), so this step no longer waits on a question; the converge in the host repository stays with a person.
