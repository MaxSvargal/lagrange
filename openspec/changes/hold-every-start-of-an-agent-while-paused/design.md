# Design

- **One check.** `Lagrange.Loop.Watch.paused/1` stays the only reader of the hold. The three starts that passed it by ask it: the deliveries, the review of a train and `Lagrange.Loop.MainRepair.start/3`, which repairs of main and of a train share.
- **Not in the unit starter.** `own_unit/4` and `systemd_run/5` also start the lander, the pin raise and the staging deploy, which run no agent and go on. `run_unit/3` also serves a person's own `run --unit`, which a pause does not refuse.
- **No failure is counted.** A held repair keeps its item, which says who paused and why, and is tried on the next tick. A held answer stays recorded and due.
- **A review that runs at the pause ends by itself.** Its finding for a repair becomes an inbox item that says the repair did not start.
- **Lost is not red.** 75, 124, 137 and 143 are exits of the host: no room, a deadline, a kill, a stop. A red step ends 1.
- **The proof again, in the script.** `lagrange-check.service` runs once per move of main and nothing restarts it, so `lagrange-green` itself proves a refused or killed tip again, three proofs at most. 124 stays as `deployment/FR-2217` has it. 130 and 143 are a cancel, so the script stops.

## Forward review

### Related changes

- `repair-a-red-main-by-itself` (`coding-loop/FR-2231`): its repair now waits for the lift.
- `review-each-landed-train` (`coding-loop/FR-12247`): its review and fix run now wait for the lift.
- `hand-an-answer-back-to-the-watch` (`coding-loop/FR-462`): its delivery now waits for the lift.
- `land-only-a-statically-green-main` (`coding-loop/FR-10188`): a lost check is no verdict.
- `report-a-whole-proof-cut-short-as-no-verdict` (`deployment/FR-2217`): says every exit but 124 marks main red; this change takes 75, 130, 137 and 143 out of that rule.

### Options

Two-way door: one condition at each start and one case in one script.

### Load and time budget

One more read of the holds per start considered. A killed proof costs at most two more proofs.

### Complexity

O(1) per tick.

### Resource bounds

Three proofs per run of `lagrange-green`, one at a time under its lock.

### Recursion and re-entry

After the lift the next tick starts what waited, under the limits every start has.

### Failure and degraded mode

A tip whose proof is lost three times keeps no verdict and green stays; the service ends 75.

### Security and tenancy

n/a: the repository's own holds and mirror files.

### Public interface

`Gatehouse.StaticCheck.run/3` may return `{:lost, output}`.

### Observability

The repair item and the `train_review` result of the tick name the pause; the journal of `lagrange-green` names the exit.

### Second and third step

Read a refused start and a taken lock of `lagrange-green` as no verdict too.
