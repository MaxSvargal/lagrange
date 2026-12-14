## ADDED Requirements

### Requirement: `coding-loop/FR-2173` - pick skips a task an open SCR names

`Lagrange.Loop.Tasks.pick/3` SHALL skip each task for which `Gatehouse.OpenSpec.Ready` reports an `:scr` error (`verification/FR-9148`), the same way it skips `:mix_task` and `:waits` errors. It SHALL record the finding's message as the skip reason. A skipped task SHALL hold the later open tasks of its group, as a held task does.

#### Scenario: the SCR-named task and its group are skipped {#coding-loop/FR-2173/S1}
- **GIVEN** an approved change whose open tasks are 2.1 and 2.2 and 3.1, and an open SCR with `Tasks: 2.1`
- **WHEN** the loop picks from the change
- **THEN** 2.1 and 2.2 are skipped, the reason names the SCR file, and 3.1 is picked

### Requirement: `coding-loop/FR-2174` - landed work is verified, not rewritten

An open task of an approved change SHALL count as landed when it names at least one scenario id and a tracked test on the base cites every scenario id it names with `@tag scenario:`. `Lagrange.Loop.HealthPass.LandedDraft` SHALL report each landed task as the finding `landed-open:REPO:CHANGE:TASK`.

When the loop picks a landed task that has a `Fault-injection:` and a `Caught-by:` line, it SHALL run a `verify` turn on the `mechanical` entry instead of a coder turn. The verify turn SHALL do all of the following:
- run the task's `Verify:` command through the gate runner of `coding-loop/FR-2158`;
- apply each named fault and run the `Caught-by` test;
- restore the code, record the results under the task and tick it.

The runner SHALL keep the turn's edit only if the edit touches nothing but `tasks.md` and that task. A verify turn whose test is red, whose fault leaves the test green, or whose edit is discarded SHALL return the task to its own tier with the reason recorded as `verify_failed`. A task SHALL get at most one verify turn. A landed task without a fault plan SHALL keep its own tier.

#### Scenario: a landed task is verified on the mechanical entry {#coding-loop/FR-2174/S1}
- **GIVEN** an approved change whose open task 8.5 is `{tier: standard}`, names `gl-core/FR-001/S2`, and has a fault plan, and a tracked test on the base that cites `gl-core/FR-001/S2`
- **WHEN** the health pass runs and the loop picks 8.5
- **THEN** the finding `landed-open:REPO:CHANGE:8.5` is reported, a `verify` turn launches on the `mechanical` entry, and no `standard` coder turn runs

#### Scenario: a surviving fault returns the task to its tier {#coding-loop/FR-2174/S2}
- **GIVEN** the same task, and a verify turn reporting that the named fault left the test green
- **WHEN** the loop picks 8.5 again
- **THEN** `verify_failed` is recorded and a `standard` coder turn runs

### Requirement: `coding-loop/FR-2175` - a triage turn checks the design's premise before a coder turn

Unless `loop: [triage: false]` is set, before the first coder turn of a task tiered `standard` or `deep`, in a change that is not `critical` and whose task names no path of `openspec/guards.txt`, the loop SHALL run one `triage` turn on the scout entry of `coding-loop/FR-2160`, under that entry's caps.

The triage SHALL read the task's text, the design decisions it cites, and the files it names. Its prompt SHALL tell it, for each cited decision that states a rule over existing code (a word such as `only`, `every`, `all`, `never`, or a required field), to search the base for one counterexample and cite it. It SHALL answer `ready` or `blocked: REASON` naming at least one `path:line`. On a `blocked` answer that names a `path:line` existing on the base, the loop SHALL park the task as `blocked_park` (`coding-loop/FR-779`) with the reason, open an orchestrator notice, and start no coder turn for it. The same park SHALL apply to every open task of the change whose text cites the decision the answer names, without a triage turn of its own.

A `blocked` answer without an existing `path:line`, or a triage that fails, times out or is refused, SHALL count as `ready`. A task SHALL be triaged once per base commit. Triage tokens SHALL be counted under the tier `triage` in the figures of `coding-loop/FR-2159`.

#### Scenario: a stale premise parks the task {#coding-loop/FR-2175/S1}
- **GIVEN** a `standard` task 1.1 whose cited design decision D1 says every `%SystemActor{}` literal can take a tenant, an open task 1.3 citing D1, and a triage answer `blocked: D1: 23 literals without a tenant, lib/resher/integrations/system_actor.ex:12`
- **WHEN** the loop picks the task
- **THEN** a `triage` turn runs on the scout entry, the task is parked with that reason, a notice is opened, no coder turn starts, and task 1.3 of the change, which cites the same decision, is parked with it and gets no triage turn

#### Scenario: a block without evidence runs the coder {#coding-loop/FR-2175/S2}
- **GIVEN** a triage answer `blocked: looks risky` naming no file
- **WHEN** the loop picks the task
- **THEN** the coder turn runs on the task's tier

#### Scenario: critical changes and the switch skip the triage {#coding-loop/FR-2175/S3}
- **GIVEN** a `deep` task of a `critical` change, and a `standard` task under `loop: [triage: false]`
- **WHEN** the loop picks each
- **THEN** no `triage` turn runs for either

### Requirement: `coding-loop/FR-2176` - an unanswered claim is deferred

If the claim remote does not answer, `Gatehouse.OpenSpec.ChangeClaim` SHALL let the task commit go ahead. It SHALL record a `claim_deferred` event naming the change, the branch and the remote. The lane's next push SHALL take the claim before it pushes. A remote that answers with a claim held by another holder SHALL still refuse the commit, as before.

#### Scenario: a silent remote does not refuse the commit {#coding-loop/FR-2176/S1}
- **GIVEN** a lane whose claim remote does not answer, and a staged task whose precommit is green
- **WHEN** the task commit runs
- **THEN** the commit is made and `claim_deferred` is recorded

#### Scenario: another holder still refuses {#coding-loop/FR-2176/S2}
- **GIVEN** a claim remote that answers that loop `b` holds the change
- **WHEN** loop `a`'s task commit runs
- **THEN** it is refused, naming loop `b`
