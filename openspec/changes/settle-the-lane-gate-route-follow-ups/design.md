## Context

Risk texts D1 to D3 of lane lgroute-1128, `~/lanes/lgroute-1128.md` (section "Risks as draft texts"). No open draft or approved change on origin/main 0e44df1a5 covers them: `heal-a-lane-gate-seat-whose-build-diverges` and `answer-a-seat-report-without-compiling` touch the seat report's build and speed, not its hold of seat 1; `compare-both-seats-load-per-core-before-a-refused-gate-falls-back` touches the tie by load, not the borrowed transport.

## Decisions

- D1: the "another seat is free" test reads the lock directories of seats 2 to N under `LANE_GATE_LOGS` (`lane-gate-REPO-N.lock`), the way the script already finds seat 1's (`lagrange-lane-gate:228`). A host with one seat never moves its clone from the seat report; the converge moves it.
- D2: the cap is a constant of 60 s in `route.ex`, as `FR-1635` says; the wall is added to the route line by the same code that prints `(borrowed)`.
- D3: `ssh -G` prints the resolved configuration without connecting; the `hostname` line is compared by `this_machine?/1`. When `ssh -G` fails the row stays a seat, as today.

## Evidence

- Code read on origin/main 0e44df1a5: `lagrange-lane-gate:225-243` (the move, `-mmin -5` stamp, seat 1's lock), `packages/gatehouse/lib/gatehouse/heavy_run/route.ex:77-81` and `:135` (borrowed figures), `packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:70-95` (`self?/1`, `this_machine?/1`).
- MEASURED by lane lgroute-1128, not re-measured: 175 of the route lines in the newest 400 loop precommit logs named `dev1@130.17.17.61` before FR-773; the dry route cases with a borrowed tie (`~/lanes/lgroute-1128-work/dry-route.txt`).
- Not measured: any refusal that names the seat report (D1) and any borrowed run that finished late (D2). The task for each starts by counting them in the loop host's gate logs and keeps the requirement only when one exists; with none it drops that requirement from the proposal, spec, contract and tasks instead.
