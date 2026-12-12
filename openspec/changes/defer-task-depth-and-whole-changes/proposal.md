## Why

The owner, 2026-12-12: unneeded work leaves the plan or is marked deferred "by the new system". In a product the new system is already in use: the task marker `{later: REASON}` (pilot commit 33c9e1537 on that product's change 82, owner 2026-12-11) and whole changes deferred to v3 (that product's roadmap items 10 and 18; changes 85-88, 115, 247 and its reconciliation set). The platform does not read `{later:}` at all. The loop may start such a task; a change with only later tasks left never counts as finished, so it is never archived, and its dependents wait, because a dependency is met only when every task is ticked (`verification/FR-1293`, `packages/gatehouse_openspec/lib/gatehouse/open_spec/dependency_met.ex:69` on base `e5652cefe0`). A change deferred to v3 stays approved and startable, and its open tasks sit in every total.

The owner, 2026-12-12, on a second case: an unreachable external service or live source never blocks development. The product's change 178 task 1.2 ended "missing_machine: EIS (zakupki.gov.ru) ... curl: (35) SSL_connect", the runner asked a person, and the run was parked. A public source the checkout cannot reach is not a missing machine: the coder builds on fixtures made from the published schemas and defers the live part.

## Evidence

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/dependency_met.ex:69` on base `e5652cefe0`: `finished?/1` is true only when every task's box is ticked.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_ready.ex:159`: every open box is a reason not to archive (`verification/FR-1073`).
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/roadmap.ex:77`: a row's task total counts every task; `state/4` makes any approved change with met dependencies `:startable` (`verification/FR-1011`).
- `packages/lagrange_loop/lib/lagrange/loop/tasks.ex:137`: `runnable?/1` reads only `{operator:}`; `{hold:}` and `{skip:}` (`coding-loop/FR-430`) keep the change `waiting` and hold its dependents, which is the opposite of what a deferral wants.
- `packages/lagrange_loop/lib/lagrange/loop/blocked.ex:16` and `packages/lagrange_loop/lib/lagrange/loop/prompt.ex:23`: every `missing_machine` note goes to a person.

## What Changes

- **A task marked `{later: REASON}` is deferred (`verification/FR-9162`).** The task reader (`gates/FR-079`, `verification/FR-9144`) says so. A deferred task does not hold its change's finish: a change whose every task is ticked or deferred is finished for the dependency rule (`verification/FR-1293`), for the readiness check and for `held/4` (`verification/FR-9123`), and a cited requirement id has landed once every task naming it that is not deferred is ticked. `archive_ready` (`verification/FR-1073`) does not count it open; the archived change keeps it listed, box open and marker on, as the record of what was deferred. The roadmap (`verification/FR-1011`), the chain figures of `metrics` (`verification/FR-1295`) and `openspec status --waiting` leave it out of the open and total counts and show it as deferred beside them. A `{later: }` with no reason is a status finding, as an empty `{hold: }` is (`verification/FR-1271`).
- **A change whose `.openspec.yaml` sets `deferred: WHEN` is deferred (`verification/FR-9163`).** Its roadmap state is `deferred` whatever its status, it is never startable, it leaves the chain figures' open count, and the roadmap lists it with the changes that depend on it; each such dependent whose dependency is not met waits with the reason "is deferred until WHEN".
- **The loop never starts a deferred task nor a deferred change (`coding-loop/FR-2635`).** The task picker (`coding-loop/FR-002`, `coding-loop/FR-235`, `coding-loop/FR-430`) passes a deferred task over without a `skipped` event, so the change is not held; the runner finishes and archives a change whose remaining tasks are all deferred (`coding-loop/FR-269`). The watch neither starts nor plans a deferred change.
- **An unreachable public source is not a missing machine (`coding-loop/FR-2636`).** A `missing_machine` note whose evidence is only a network failure (a curl error, a failed DNS lookup, a refused or timed-out connection, a failed TLS handshake) naming a public host name, and no IP address, `localhost` or ssh connection, is sent back to the coder (`coding-loop/FR-780`): build on fixtures from the source's published schemas, mark the live part `{later: live check HOST}`, and end the turn. The runner neither asks a person nor parks the run for it. The coder's system prompt and the lane protocol say the same.

## Non-Goals

- A register the deferred tasks of an archived change are carried to: they stay listed in the archived `tasks.md`, which the archive index and `git grep` already reach.
- A command that writes `{later:}` or `deferred:`: a person or an agent edits the line.
- Reading `{later:}` on the base the watch last read, as `coding-loop/FR-430` does for `{hold:}`: a deferral only lets work go on, so the run's own tree decides.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-9162` (a deferred task), `verification/FR-9163` (a deferred change), beside `verification/FR-1293`, `verification/FR-1073`, `verification/FR-1011` and `verification/FR-1295`.
- `coding-loop`: `coding-loop/FR-2635` (the loop and a deferral), `coding-loop/FR-2636` (an unreachable public source), beside `coding-loop/FR-002`, `coding-loop/FR-430` and `coding-loop/FR-780`.
