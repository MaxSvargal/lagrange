## Context

Before a coder turn, the loop runs three checks:
- `Tasks.pick/3` (`packages/lagrange_loop/lib/lagrange/loop/tasks.ex:53-88`) drops markers, attended tasks and readiness errors of kind `:mix_task` and `:waits`.
- `Ready.held/3` drops tasks that an unmet dependency holds (`verification/FR-9123`).
- The watch claims the change (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1493-1499`).

The coder discovers everything else by reading the change. That reading is most of a turn's tokens.

## Evidence

The manual run of 2026-12-09 on RESHER main `1ad871ee4` used desktop subagents with the coder prompt of the loop:

| Task | Blocker | Sonnet (medium) | Opus | Caught today by |
|---|---|---|---|---|
| 156/2.1 | proposed SCR, `Tasks: 2.1, 3.1, 4.1` | stop, 99.5k | stop, 88.6k | nothing |
| 139/1.2 | proposed SCR, `Tasks: 1.2-13.2` | stop, 86.9k | stop, 81.5k | `FR-9123` (also unmet 82) |
| 112/6.2 | 4 unmet `depends_on` | stop, 94.1k | stop, 88.3k | `FR-9123` |
| 67/1.3 | 21 unmet `depends_on` | stop, 95.6k | stop, 92.4k | `FR-9123` |
| 08/8.5 | code and test on main, unticked | verified, 89.7k, commit refused (claim) | - | nothing |
| 231/1.1 | design premise false on main | - | stop, 89k | nothing |

`FR-9123` was checked by running `Roadmap.build/1` from Lagrange `06c0c47e2c` over that tree: 67/1.3, 112/6.2 and 139/1.2 are held, with state `:waiting`. RESHER's pinned gatehouse_openspec has no task-level `held` and keeps those changes `:waiting` whole, so its loop would not pick them either. The script that chose the tasks did not apply `FR-9123`; that was its own gap, not the loop's.

## Decisions

- **SCR coverage is read from both forms.** `Covers: tasks.md#N` is the Lagrange form. `Tasks:` lists (comma-separated ids and `A.B-C.D` ranges) are the form RESHER writes, under a Russian header. The package matches `Tasks:` and any header a product lists in `scr: [task_headers: [...]]`, so no Cyrillic and no product name enters the package; RESHER lists its header in its own `.gatehouse.exs`. A range covers every task id between its ends in `(group, number)` order, so `1.2-13.2` covers 3.4. Accepted, applied, rejected, withdrawn and superseded SCRs cover nothing. An SCR with no `Status:` line counts as open: its author has not decided yet.
- **`:scr` is a readiness error, not a pick rule.** Readiness is the one place `pick`, `gatehouse.openspec.ready` and the orchestrator read. The error names the SCR file so the reason shows in `skipped`.
- **Landed work goes to a verify turn, not a tick by the runner.** A cited scenario proves that someone wrote the test. It does not prove that the test catches the fault. The verify turn runs on the `mechanical` entry because its work is fixed: run the `Verify:` command, apply the named `Fault-injection`, see the `Caught-by` test go red, restore, record and tick. 08/8.5 shows that sonnet spends 89.7k on this work when it is handed over as a coder task. Without a `Fault-injection` line, the verify turn does not guess one: the task keeps its own tier.
- **The triage runs on the scout entry with its caps** (`coding-loop/FR-2160`): haiku, read-only tools, an answer cap. It reads the task line, the design decisions the task cites by `D<n>` or heading, and the files it names. Its question is whether the premise those decisions state holds on the base. `blocked` must cite a file and line. An answer without one counts as `ready`, because a vague block would stop good work (the user rule).
- **A blocked triage parks the task, not the change.** `blocked_park` (`coding-loop/FR-779`) with the triage's reason. `Blocked.lift` lifts it when the cited file changes. Other tasks of the change run unless they follow the parked one in its group.
- **An unanswered claim is deferred, not refused.** The watch already treats `:error` as taken. A lane that cannot reach the remote cannot push either, and its push re-claims. Refusing the local commit only throws away the turn. An answer that names another holder still refuses, as today.

## Risks / Trade-offs

- [An SCR written in a third form, such as a bullet list of tasks] -> it is not read. The coder still stops, as today. The readiness warning list shows which SCRs cover nothing, so the author can fix the form.
- [The triage blocks a task that was fine] -> a person or the orchestrator lifts the park, and the overturned share is the guard metric.
- [The triage passes a stale premise] -> the coder stops, as today. Cost: one haiku turn on top.
- [A cited scenario from an older, different task] -> the verify turn sees the test red or the fault survive and returns the task to its tier.
- [A deferred claim lets two loops commit the same change locally] -> only one push wins the claim, and the other lane's push is refused and recorded, as it is for any race today.

## Forward review

### Related changes

- `declare-each-turn-kind-once`, `check-every-verdict-by-its-subjects`: depended on. Triage and verify land as turn kinds, and triage answers through the subjects schema.
- `route-each-task-by-its-tier`: depends. It supplies the tier entries and the gate runner (`coding-loop/FR-2158`) that the verify turn uses.
- `give-loop-coders-a-haiku-scout-and-a-stable-prefix`: depends. It supplies the scout entry and its caps.
- `prove-cheap-tier-tests-catch-faults`: independent. It checks test strength after the commit. This change acts before the turn.

### Options

Two-way door: `loop: [triage: false]` turns the triage off, and without SCRs or cited scenarios the other paths do nothing.

### Load and time budget

Per picked task:
- one SCR read per change, cached by the readiness pass;
- one `git grep` of scenario tags per run, already done by `LandedDraft`;
- one haiku turn for `standard`/`deep` tasks only.

### Complexity

Linear in SCR files and in the task ids of one change.

### Resource bounds

Triage answers are capped by the scout's answer cap. Parked tasks are rows of the existing `blocked` store.

### Recursion and re-entry

A triage turn never starts a coder turn or another triage turn. A verify turn that fails returns the task to its tier once. The next pick runs the coder.

### Failure and degraded mode

- A triage turn that fails or times out counts as `ready`.
- An unreadable SCR covers nothing and is warned.

### Security and tenancy

No tenant data. The triage tools are read-only, and the scout's hook denies writes.

### Public interface

- The `:scr` readiness kind.
- The `landed-open:` health finding.
- The `claim_deferred`, `triage_blocked` and `verify_turn` events.
- `loop: [triage: false]`.

### Observability

Metric `stopped_turns_per_week`, from the event log (coder turns with no commit whose report says blocked):
- Baseline: 11 of 11 in the manual run of 2026-12-09. On the loop hosts, the week before landing, measured by `mix lagrange.loop metrics --tokens --days 7`.
- Target: half of that baseline within two weeks of landing.
- Guards:
  - `triage_blocked` that a person overturns stays at or below 10%;
  - triage tokens per task stay below 15% of the `standard` coder turn median;
  - verify turns that return the task to its tier stay at or below 30%. Above that, cited scenarios are not a good signal, and the change is reviewed.

### Second and third step

If verify turns pass at a high rate, the runner can tick a landed task whose fault plan a deterministic mutation confirms, with no model turn.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/tasks.ex:57-62`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/scr.ex:16-25`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/dependency_met.ex:134-171`,
`packages/lagrange_loop/lib/lagrange/loop/health_pass/landed_draft.ex:1-30`,
`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1498-1499`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/change_claim.ex:64-69`.
