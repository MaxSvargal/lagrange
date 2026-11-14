## Why

Every way to keep the loop off a change today lives in the loop's
database of one host: `pause --change` and `stop --hold`
(`stop-one-loop-and-hand-its-change-back`, `coding-loop/FR-396`),
`pause --unprioritized`, and the spend holds. A hold placed on one host is
unknown to a second checkout or a new host, is lost with the database, and
leaves no trace in git of who held what and why. A person who wants "do
not touch this change until I review it" has no durable, reviewable place
to say it, and no way to stop the loop at one task of a change while the
earlier tasks run. `priority:` and `autonomy:` already steer the loop from
a change's `.openspec.yaml`; a hold belongs beside them.

A second gap: an unknown key in `.openspec.yaml` is ignored today, so a
misspelled `hlod:` would let the loop start the very change the person
meant to stop.

Metric: changes worked by the loop while a person or the orchestrator meant
them held, counted from `intervention` events of `stop`: one on 2026-11-13
(`stop-one-loop-and-hand-its-change-back`, Why); target 0 for a change
whose hold was committed.

## What Changes

- **`hold: REASON` in `.openspec.yaml` (`coding-loop/FR-427`)**: the watch,
  reading the base it runs on, claims and starts nothing for the change; a
  running loop finishes `stopped` before its next agent turn, keeping its
  work; a commit removing the key lifts it.
- **Two sources side by side (`coding-loop/FR-428`)**: a file hold and a
  database hold each hold the change; neither lifts the other; `status`
  names each hold's source (`file at SHA8` with `hold_by`, or `database`
  with `--by`).
- **`hold` and `unhold` commands (`coding-loop/FR-429`)** write the key in
  one commit as `priority` does, with `hold_by:`; the orchestrator lifts
  only its own holds, the person lifts any.
- **Task markers `{hold: REASON}` and `{skip: REASON}` (`coding-loop/FR-430`)**:
  a barrier and a gap in the picker, read from the base and from the run's
  tree.
- **Known keys only (`verification/FR-1271`)**: an unknown key, or a bad
  `hold`/`hold_by` value, is a check finding and keeps the watch off the
  change.
- **No agent places or lifts a hold (`verification/FR-1272`)**, as no agent
  approves (`verification/FR-1009`).

## Non-Goals

- The database hold commands themselves: `pause --change`, `resume
  --change` and `stop --hold` belong to
  `stop-one-loop-and-hand-its-change-back` and its amendment; this change
  only reads their holds beside the file's.
- Holding a whole stream or the repository from a file.
- A hold that expires by time.
- Signing a hold: the commit's author and trailer are the record.

## Risks and decided questions

- **Q1. Who may write and lift the key?** Decided by this draft: the
  person may add and remove any hold; the orchestrator may add a hold,
  recorded `hold_by: orchestrator`, and lift only such a hold; an agent and
  the runner may do neither. A person's hold is a deliberate stop ("not
  until I review"), so the orchestrator, which runs with standing autonomy,
  must not overrule it; the orchestrator's own holds steer parallel work
  (a change worked in a lane), and making the person lift those would wake
  the person for the orchestrator's bookkeeping. A key without `hold_by`
  counts as the person's, so a hand edit is never weaker than intended.
- **Q2. Precedence.** Decided: any standing hold holds; the file and the
  database are independent, and the stricter state wins. A person's `run
  CHANGE` passes over a file hold and prints it, as it does for the
  database holds (`coding-loop/FR-233/S5`); the orchestrator's is refused.
- **Q3. Task markers.** Decided: the person or the orchestrator may add or
  remove `{hold:}` and `{skip:}` markers; no `hold_by` is kept per task. A
  person who needs a stop the orchestrator cannot lift uses the change's
  key.
- **Q4. The claim on a held change.** Decided: a running loop stopped by a
  file hold keeps its claim, as `stop` does by default
  (`coding-loop/FR-395/S2`); `release` stays the explicit path.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-427` to `coding-loop/FR-430`.
- `verification`: adds `verification/FR-1271` and `verification/FR-1272`.

## Impact

- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.Status` (the key list,
  the `hold`/`hold_by` values, the task markers and the actor diff rule),
  `Gatehouse.OpenSpec.Tasks` (the two markers), the dialect settings
  (`metadata_keys`), and `docs/agents/conventions.md`, Change metadata.
- `packages/lagrange_loop`: `Lagrange.Loop.Watch` (`read/2` reads `hold`,
  `decide/2` holds the change, the mirror of a file hold), `Lagrange.Loop.Runner`
  (the hold check before a turn), `Lagrange.Loop.Tasks` (the markers),
  `Lagrange.Loop.Status` (the sources), a `Lagrange.Loop.FileHold` beside
  `Lagrange.Loop.Priority`, and `Mix.Tasks.Lagrange.Loop` (`hold`,
  `unhold`, `run --by orchestrator` refusal).
- The orchestrator skill's loop reference names `hold`/`unhold` for a
  durable hold and `pause --change` for an instant one.
