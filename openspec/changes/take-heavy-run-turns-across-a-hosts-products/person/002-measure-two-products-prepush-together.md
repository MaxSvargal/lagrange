Recommended: run it after person/001 is done, at an hour with no other proof queued
Blast-radius: contained
Command: ssh dev1@130.17.17.61 'lagrange-prepush resher main && lagrange-prepush lagrange main'

# Measure two products' prepush started together on the loop host

After person/001, start the RESHER and the Lagrange `prepush` of `main` at the same moment, as `dev1` on the loop host (the command above), wait for each with `lagrange-prepush --wait <id or short sha>` and note each run's wall-clock and its count of test timeouts. Run the pair twice. Record the four readings under task 2.2 with `MEASURED <date>` and a row in `docs/agents/measurements.md`, then tick 2.2 and add a `Done: <YYYY-MM-DD> <who>` line here. The target (proposal): no test timeout, and the pair's wall-clock within the sum of the solo runs plus 10%.

Task 2.2 of tasks.md.
