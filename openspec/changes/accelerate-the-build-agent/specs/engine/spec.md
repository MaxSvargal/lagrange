## MODIFIED Requirements

### Requirement: `engine/FR-545` — each engine event kind has a stated meaning and ordering

The engine's event kinds (`Lagrange.Engine.RunEvent.kinds/0`) SHALL each mean
and guarantee the following, and no kind SHALL be emitted that this table
does not list:

| Kind | Meaning and guarantee |
|---|---|
| `plan`, `self_check` | Emitted as each is produced, not batched at the end of the stage. |
| `stage_started`, `stage_finished` | Ordered: a stage's start precedes its finish. |
| `handoff` | Carries what was handed on. Emitted after the predecessor's `stage_finished`; not guaranteed to precede the successor's `stage_started`. |
| `gate_opened` | Carries the decision the gate awaits. |
| `gate_decided` | Carries the gate and the decision. Emitted for a rejection as well as an approval. |
| `verification_attempt` | An attempt still in progress is distinguishable from its final outcome. |
| `model_output` | Model prose as produced. Model-authored, so a different safety class from platform text. |
| `tool_call` | One row per invocation, with id, name, input, result and outcome. The result is a later `tool_call` with the same id. A failure is distinguishable from an empty result. A call a sub-agent made names the call that spawned it as `parent_tool_use_id`; no other row carries the key. |
| `terminal` | Exactly one per run. |
| `harness_event` | The harness's own lifecycle (a session opened, a retry waited out, a context window compacted), with its `subtype`. Platform-authored; never folded into `model_output`. |
| `page_set_bound_raised` | A design launch raised the page-set bound. Emitted by the launch, not by a stage. |
| `declaration_read_as` | A stored retired declaration was read as the one it names: `pipeline`, `from`, `to`. |
| `check_judged` | One declared check judged one stage: `stage_id`, `check`, `verdict` (`passed`, `failed`, `not_run`), `blocking`. |
| `proof_passed`, `proof_not_run` | The build proof's outcome for a change: it held, or it was not run. |
| `stage_skipped` | Written by the retired planner switch; older runs keep their rows and nothing reads them. |
| `tool_withheld` | A launch went without a tool its profile granted: `tool` and `reason`. The tool was never offered. |
| `phase_changed` | One per design phase transition, on the run's own transcript. |
| `dropped_acceptance_test` | The Verifier upheld the Coder's objection to an acceptance test: `path` and `reason`. |
| `run_restored` | What restoring a failed run did: `outcome` (`restored` or `left`) and `ref`. |
| `step_compensated`, `compensation_failed` | A failed flow undid a step (`step`), or could not (`step` and `reason`). |
| `signal_received` | A signal a flow run was sent: `name` and `payload`. |
| `artifact_recorded` | An artifact's row committed: `artifact_id` and `type`, on the producing stage. |

#### Scenario: the code's kinds and the table agree {#engine/FR-545/S1}
- **WHEN** the set `Lagrange.Engine.RunEvent.kinds/0` returns for the engine is compared with this table
- **THEN** every kind is in both

#### Scenario: a run has exactly one terminal event {#engine/FR-545/S2}
- **WHEN** a run ends, by success, failure or cancellation
- **THEN** its event log holds exactly one `terminal` event

#### Scenario: a sub-agent's call names its spawning call {#engine/FR-545/S3}
- **GIVEN** a harness stream where a sub-agent spawned by call `spawn` invokes a tool and its result comes back
- **WHEN** the engine writes the `tool_call` rows of both
- **THEN** each row carries `parent_tool_use_id` `spawn`, and a top-level call's rows carry no such key
