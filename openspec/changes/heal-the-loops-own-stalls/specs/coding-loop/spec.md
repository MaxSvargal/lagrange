## ADDED Requirements

### Requirement: `coding-loop/FR-10180` - a failed delivery is retried with a backoff, then the orchestrator is alerted

The watch SHALL start a decided item's delivery again after a failed one: the first retry at once, and after n counted failures (n of 2 or more) no sooner than 60 s * 2^(n-2) after the newest. A failure the host caused (no free slot, a platform end) SHALL count towards no try. At the third counted failure the watch SHALL clear the decision, name the fault on the item and raise one `harness:delivery:RUN8` item addressed to the orchestrator, so no run waits behind a decided item that is not delivered.

#### Scenario: a delivery that keeps failing raises one harness item {#coding-loop/FR-10180/S1}
- **GIVEN** a run waiting on an ask whose answer is recorded
- **WHEN** its delivery fails twice, then a third time
- **THEN** it is due at once after the first failure, 60 s after the second, and the third leaves one `harness:delivery:` item for the orchestrator naming the three tries

### Requirement: `coding-loop/FR-10181` - an orphan the host caused spends no resume

When the watch records a loop orphaned by a run unit the host ended (`Crashes.unit_class/2` is `platform`: an OOM kill or a signal), the `orphaned` event SHALL carry `harness: true`, so the answer that resumes its run spends none of the run's `Reap.limit/0` resumes. The reap SHALL read the newest `orphaned` event of the loop.

#### Scenario: an OOM-killed unit is a harness stop {#coding-loop/FR-10181/S1}
- **GIVEN** two run units, one ended `oom-kill`, one ended `exit-code`
- **WHEN** the watch orphans their loops
- **THEN** the first `orphaned` event holds `harness: true` and the second `harness: false`

### Requirement: `coding-loop/FR-10182` - an escalation naming a harness cause never asks the person

A blocked note of kind `spec_contradiction` or `product_question` whose text, `on` or evidence names a slot, a seat, `deps`, a template or a compile step SHALL hold its run on `env:CAUSE` with `blocked_kind` `environment`, with no ask; the hold lifts on the next pass, which runs the task again. At `Blocked.env_limit/0` holds of one task the orchestrator SHALL get one `harness:CHANGE:TASK:CAUSE` alert. The kinds that protect a person (`data_loss`, `money`, `security`, `tenant_isolation`, `irreversible`) SHALL always ask.

#### Scenario: harness phrases hold, a harm or a product choice asks {#coding-loop/FR-10182/S1}
- **GIVEN** the notes "seat test template not building", "slot prepare must fetch lagrange 3bd1bf08 into slot deps" and "compile flags a missed alias", a `security` note naming deps and a product question on a currency
- **WHEN** the runner routes them
- **THEN** the first three hold on `env:seat`, `env:slot` and `env:compile` with no person item, and the last two ask

### Requirement: `coding-loop/FR-10183` - a missing mutation run warns and starts

A critical change whose `finish: [critical:]` names no `mix gatehouse.mutate` command SHALL start; the runner SHALL keep one open `notice` item `preflight:mutate:CHANGE` addressed to the orchestrator naming it.

#### Scenario: a critical change without a mutation run starts with a notice {#coding-loop/FR-10183/S1}
- **GIVEN** a critical change and `finish: [critical: ["mix gatehouse.openspec.check"]]`
- **WHEN** the loop starts it
- **THEN** the coder turn runs and one notice `preflight:mutate:c` names `finish: [critical:]` and `gatehouse.mutate`; with a mutate command there is no notice

### Requirement: `coding-loop/FR-10184` - admission counts the run slice's measured memory

While units run, the watch SHALL take no more turn and delivery slots than the running units plus the run slice's headroom (`MemoryMax` less `MemoryCurrent` of `lagrange-runs.slice`) over the larger of a running unit's mean use and the profile's `run_memory`, so a start waits instead of the kernel killing a run. A slice with no bound in bytes, or no running unit, SHALL bound nothing.

#### Scenario: a full slice takes no new turn {#coding-loop/FR-10184/S1}
- **GIVEN** a slice of 47 GiB holding 7 units
- **WHEN** they use 42 GiB, 21 GiB, or 7 GiB with a `run_memory` of 4 GiB
- **THEN** the slots are 7, 15 and 17
