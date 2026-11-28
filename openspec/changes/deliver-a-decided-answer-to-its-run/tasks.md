## 1. Answers

- [ ] 1.1 (`coding-loop/FR-1509`) `run` delivers a recorded answer of a waiting run before it holds the change on it; a run with no recorded answer still holds. Test: a decided ask and a `run --from` of its loop resume the task.

## 2. Holds and waits

- [ ] 2.1 (`coding-loop/FR-1510`) A memory hold's ask leads with the peak line and its fix; report-only findings never become the ask. Test: a step with a report finding and a memory overrun.
- [ ] 2.2 (`coding-loop/FR-1511`) A heavy-seat wait that runs out parks the loop `waiting` on the seat as an orchestrator item, resumed by the next tick or `run --from`. Test: a held seat past the wait.
