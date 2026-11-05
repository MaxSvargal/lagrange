# Engine behaviour with no requirement

Task 3.1 of `specify-the-core-before-more-tooling`, read on 2026-11-05 from
`lagrange_engine`'s public and extension modules (`@moduledoc tier:`), the
surface `state-the-public-surface` publishes. A module is listed when its
source cites no requirement the `engine` spec holds. Citations of ids no
spec holds count as none and are shown, since they mark behaviour that once
had a requirement. A module that cites
another capability's living id is still listed, with that id shown: one
citation of `metering/FR-034` in `Budget` covers one rule, not the module.

The reading is mechanical: each `lib/**/*.ex` under the package, its
`@moduledoc tier:`, and every
`<capability>/FR-<n>` it names, matched against the `### Requirement:`
headings of `openspec/specs/*/spec.md` and of open changes' delta specs.

## Groups, in the order to specify them

Each group lands as its own small change with residue only: what an Ash
declaration cannot state (design D3).

1. **How a run stops and hears a person**: cancellation by cause, idempotent
   re-cancel, cascades from a tenant, a thread or a parent; a person's
   directive delivered exactly once. `Cancellation`, `Directives`,
   `RunDirective`. Opened as `specify-how-a-run-stops-and-hears-a-person`.
2. **Stage leases and crash recovery**: a stage held by one node, found
   again after a crash. `StageRunner`, `StageExecution`, `Restore`,
   `Restorable`.
3. **Tenant admission**: a cap on a tenant's live runs. `TenantAdmission`.
4. **Gates a person answers**: expiry, reject and carry-on beyond
   `engine/FR-454`, pause and resume. `GateAnswers`, `Waiting`,
   `Escalation`.
5. **Flow step retry and compensation**. `Flow.Step`, `Flow.Stranded`,
   `Continuation`.
   Deferred: waits for run-a-flow (`run-a-flow-through-one-deep-interface`),
   which reshapes flow retry and compensation.
6. **Walls and invariants**. `Invariants`, `Invariant`, `Walls`, `RunWall`.
7. **Run archive and compaction**. `RunArchive`, `RunFactsMove`.
8. **Executor replay**. `Executor.Recording`, `Evals.*`.
9. **Profile and prompt resolution**. `ProfileSource`, `PromptSource`,
   `Prompt`, `Budget`.
10. **Reading a run**: events, feed, atlas, tracing. `Events`, `Feed`,
    `Atlas`, `Tracing`, `EventCatalogue`. Mostly declared shape; likely
    little residue.

## Drift found on the way

- `engine/FR-454` names `Gates.decide/3`; only `decide/4` exists.
- `engine/FR-448` names `Test.Coverage.unreached/2`, which no module defines.

Neither is fixed here: specs change only by archiving a change.

## Modules

Read 392 modules; 129 public or extension; 94 cite none, 16980 lines.

### lagrange

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Tracing` | public | 358 | 14 | observability/FR-004 | - |
| `Lagrange.Deliverables` | extension | 53 | 1 | agents/FR-489 | - |

### lagrange/deliverables

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Deliverables.Naming` | extension | 81 | 4 | agents/FR-489 | - |

### lagrange/engine

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Engine.Atlas` | public | 735 | 7 | - | agents/FR-278, agents/FR-396 |
| `Lagrange.Engine.RunFactsMove` | public | 568 | 3 | - | agents/FR-541, agents/FR-546 |
| `Lagrange.Engine.GateAnswers` | public | 486 | 7 | testing/FR-034 | - |
| `Lagrange.Engine.Declaration` | extension | 431 | 0 | - | agents/FR-289, agents/FR-392, agents/FR-415, agents/FR-421, agents/FR-425, agents/FR-439, agents/FR-468, agents/FR-543 |
| `Lagrange.Engine.RunEvent` | public | 426 | 1 | model-access/FR-030 | agents/FR-272, agents/FR-313, agents/FR-335, agents/FR-395, agents/FR-410, agents/FR-431, agents/FR-460, agents/FR-463, agents/FR-465 |
| `Lagrange.Engine.StageRunner` | public | 416 | 16 | - | agents/FR-397 |
| `Lagrange.Engine.Budget` | public | 402 | 13 | metering/FR-034, metering/FR-035, metering/FR-037 | agents/FR-424, agents/FR-425, agents/FR-426 |
| `Lagrange.Engine.Prompt` | public | 354 | 14 | - | agents/FR-279, agents/FR-280, agents/FR-290, agents/FR-294 |
| `Lagrange.Engine.StageExecution` | public | 348 | 1 | model-access/FR-029 | agents/FR-255, agents/FR-425 |
| `Lagrange.Engine.TenantAdmission` | public | 306 | 3 | - | - |
| `Lagrange.Engine.Thread` | public | 287 | 0 | - | agents/FR-443 |
| `Lagrange.Engine.RunDirective` | public | 248 | 0 | - | - |
| `Lagrange.Engine.Escalation` | public | 231 | 7 | - | agents/FR-289, agents/FR-336 |
| `Lagrange.Engine.Conversation` | public | 230 | 10 | - | agents/FR-443 |
| `Lagrange.Engine.Feed` | public | 229 | 11 | - | agents/FR-460 |
| `Lagrange.Engine.ClientError` | public | 228 | 0 | - | - |
| `Lagrange.Engine.Directives` | public | 223 | 7 | - | - |
| `Lagrange.Engine.Events` | public | 217 | 7 | - | - |
| `Lagrange.Engine.RunWall` | public | 216 | 0 | - | agents/FR-291, agents/FR-292 |
| `Lagrange.Engine.Suggestions` | public | 208 | 8 | - | agents/FR-293 |
| `Lagrange.Engine.Walls` | public | 203 | 6 | - | agents/FR-291 |
| `Lagrange.Engine.Runtime` | public | 171 | 9 | - | - |
| `Lagrange.Engine.Restore` | public | 157 | 4 | - | agents/FR-335 |
| `Lagrange.Engine.Continuation` | public | 152 | 2 | - | - |
| `Lagrange.Engine.StageTools` | public | 149 | 8 | model-access/FR-030 | agents/FR-285, agents/FR-429 |
| `Lagrange.Engine.RunArchive` | public | 146 | 3 | - | agents/FR-431 |
| `Lagrange.Engine.Cancellation` | public | 144 | 4 | - | agents/FR-464, agents/FR-468 |
| `Lagrange.Engine.Waiting` | public | 143 | 5 | - | agents/FR-325 |
| `Lagrange.Engine.Invariants` | public | 138 | 6 | - | agents/FR-265, agents/FR-392 |
| `Lagrange.Engine.Routes` | public | 130 | 16 | - | agents/FR-282, agents/FR-289, agents/FR-394 |
| `Lagrange.Engine.ReplySuggestion` | public | 115 | 0 | - | agents/FR-293 |
| `Lagrange.Engine.Lifecycle` | extension | 85 | 0 | - | agents/FR-392, agents/FR-444 |
| `Lagrange.Engine.PromptSource` | extension | 75 | 0 | platform/FR-036 | agents/FR-392 |
| `Lagrange.Engine.RunStatus` | public | 75 | 5 | - | agents/FR-493 |
| `Lagrange.Engine.Observation` | public | 74 | 5 | observability/FR-001, observability/FR-002, observability/FR-006 | - |
| `Lagrange.Engine.TerminalCause` | public | 74 | 4 | - | agents/FR-392 |
| `Lagrange.Engine.EventCatalogue` | public | 65 | 8 | webhooks/FR-002 | - |
| `Lagrange.Engine.Attachments` | public | 59 | 2 | - | - |
| `Lagrange.Engine.Digest` | public | 50 | 5 | - | agents/FR-290 |
| `Lagrange.Engine.Telemetry` | public | 44 | 1 | - | - |
| `Lagrange.Engine.Observer` | extension | 37 | 0 | admin-console/FR-027 | agents/FR-278, agents/FR-392 |
| `Lagrange.Engine.Invariant` | extension | 35 | 0 | - | agents/FR-265 |
| `Lagrange.Engine.Transitions` | public | 35 | 4 | - | - |
| `Lagrange.Engine.Check` | extension | 33 | 0 | - | agents/FR-409 |
| `Lagrange.Engine.Role` | public | 32 | 2 | - | agents/FR-392, agents/FR-394 |
| `Lagrange.Engine.GateKind` | public | 30 | 0 | - | agents/FR-392 |
| `Lagrange.Engine.ProfileSource` | extension | 21 | 0 | platform/FR-036 | agents/FR-275, agents/FR-392 |
| `Lagrange.Engine.Restorable` | extension | 18 | 0 | - | agents/FR-335 |

### lagrange/engine/atlas

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Engine.Atlas.Mermaid` | public | 199 | 3 | admin-console/FR-037 | agents/FR-278, agents/FR-297 |

### lagrange/engine/check

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Engine.Check.Context` | public | 20 | 0 | - | - |

### lagrange/engine/evals

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Engine.Evals.ExperimentArm` | public | 122 | 0 | - | agents/FR-283 |

### lagrange/engine/evals/replays

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Engine.Evals.Replays.Command` | public | 81 | 1 | admin-console/FR-031 | agents/FR-423 |

### lagrange/engine/executor

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Engine.Executor.Recording` | public | 382 | 15 | - | agents/FR-420, agents/FR-421, agents/FR-422 |

### lagrange/engine/flow

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Engine.Flow.Stranded` | public | 82 | 3 | - | agents/FR-543 |
| `Lagrange.Engine.Flow.Step` | extension | 72 | 1 | - | agents/FR-461, agents/FR-480 |
| `Lagrange.Engine.Flow.Context` | public | 19 | 0 | - | agents/FR-461 |

### lagrange/engine/harness

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Engine.Harness.Event` | public | 34 | 0 | - | - |

### lagrange/engine/pipeline

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Engine.Pipeline.Info` | public | 91 | 13 | - | agents/FR-392 |

### lagrange/engine/port

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Engine.Port.RunView` | public | 92 | 4 | - | agents/FR-282 |
| `Lagrange.Engine.Port.EventView` | public | 84 | 3 | - | - |

### lagrange/engine/profiles

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Engine.Profiles.Loader` | public | 251 | 4 | model-access/FR-028, model-access/FR-064 | agents/FR-275 |
| `Lagrange.Engine.Profiles.Layer` | public | 196 | 0 | - | agents/FR-275 |
| `Lagrange.Engine.Profiles.Defaults` | public | 192 | 5 | model-access/FR-031 | agents/FR-275, agents/FR-276, agents/FR-293, agents/FR-323, agents/FR-324, agents/FR-424 |
| `Lagrange.Engine.Profiles.Subjects` | public | 177 | 14 | model-access/FR-036 | agents/FR-275 |

### lagrange/engine/prompt

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Engine.Prompt.Preview` | public | 283 | 7 | admin-console/FR-029 | agents/FR-294 |
| `Lagrange.Engine.Prompt.Template` | public | 206 | 11 | - | agents/FR-279 |
| `Lagrange.Engine.Prompt.Subject` | public | 189 | 11 | - | agents/FR-280 |
| `Lagrange.Engine.Prompt.Versions` | public | 139 | 6 | - | agents/FR-280 |
| `Lagrange.Engine.Prompt.Fragment` | public | 114 | 6 | platform/FR-038 | agents/FR-294 |
| `Lagrange.Engine.Prompt.Fragments` | extension | 54 | 2 | platform/FR-038 | - |
| `Lagrange.Engine.Prompt.Selected` | public | 41 | 2 | - | agents/FR-280 |

### lagrange/engine/roles

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Engine.Roles.Model` | public | 850 | 10 | metering/FR-026, model-access/FR-027, model-access/FR-030, model-access/FR-064 | agents/FR-264, agents/FR-275, agents/FR-276, agents/FR-281, agents/FR-288, agents/FR-290, agents/FR-291, agents/FR-323, agents/FR-379, agents/FR-421, agents/FR-425 |
| `Lagrange.Engine.Roles.Base` | extension | 649 | 21 | - | agents/FR-281, agents/FR-291, agents/FR-474 |
| `Lagrange.Engine.Roles.PromptSections` | extension | 366 | 15 | - | agents/FR-288, agents/FR-307, agents/FR-323 |
| `Lagrange.Engine.Roles.Method` | extension | 306 | 16 | model-access/FR-064 | agents/FR-279, agents/FR-280, agents/FR-290 |
| `Lagrange.Engine.Roles.OutputContract` | public | 208 | 10 | - | agents/FR-281 |
| `Lagrange.Engine.Roles.Reply` | public | 179 | 7 | - | - |
| `Lagrange.Engine.Roles.Role` | extension | 73 | 0 | - | agents/FR-278, agents/FR-474 |

### lagrange/engine/roles/model

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Engine.Roles.Model.Harness` | public | 185 | 5 | - | - |
| `Lagrange.Engine.Roles.Model.Transcript` | public | 129 | 4 | - | - |
| `Lagrange.Engine.Roles.Model.Identity` | public | 122 | 5 | - | - |

### lagrange/engine/runtime

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Engine.Runtime.Watcher` | public | 127 | 5 | - | - |

### lagrange/engine/tenants

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Engine.Tenants.ActiveCache` | public | 58 | 3 | tenancy/FR-018 | - |
| `Lagrange.Engine.Tenants.OnlyWhileActive` | public | 35 | 2 | tenancy/FR-018 | - |

### lagrange/engine/tool

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Engine.Tool.Context` | public | 19 | 0 | - | agents/FR-415 |

### lagrange/engine/walls

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Engine.Walls.Detect` | public | 140 | 5 | - | agents/FR-291 |

### lagrange/engine/workers

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Engine.Workers.RawCaptureSweepWorker` | public | 160 | 4 | - | agents/FR-264, agents/FR-422 |
| `Lagrange.Engine.Workers.CompactRunHistoryWorker` | public | 72 | 3 | - | agents/FR-431 |

### lagrange/tracing

| Module | Tier | Lines | defs | Other capabilities cited | Ids no spec holds |
|---|---|---|---|---|---|
| `Lagrange.Tracing.Egress` | public | 223 | 6 | observability/FR-004, observability/FR-011 | - |
| `Lagrange.Tracing.Sampler` | public | 141 | 4 | observability/FR-010 | - |
| `Lagrange.Tracing.RunIds` | public | 47 | 4 | observability/FR-004 | - |
