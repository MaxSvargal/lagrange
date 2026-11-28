## Context

The coder learns what a blocker is from one sentence of its system prompt
and reports it in a free string. The runner cannot tell a wait from a
person item without reading that string, so every blocked note parks as an
ask. This change gives the coder the vocabulary, the schema a shape, and
the runner a route per kind.

## Evidence

- Reported by the orchestrator from the inboxes of both loops on `dev1`,
  2026-11-23: blocked asks reading "task 2.1 depends on task 1.1, which has
  not landed on this branch", "Gate not run: queued behind mix gatehouse.run
  prepush", "I didn't see a test result or run mix precommit" and "a person
  has to commit the test edit (test_integrity)".
- MEASURED 2026-11-23 from `origin/main` (`c75688f9c`): the system prompt's
  only blocker rule is at
  `packages/lagrange_loop/lib/lagrange/loop/prompt.ex:18` to `:20`; the
  schema's `blocked` is `{"type": "string"}` (`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:52`); the runner
  takes any non-empty string as the overflow outcome `blocked`
  (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2537`,
  `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2572`) and parks it with the ask `blocked: task ID: TEXT`
  (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2630`, `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2704`).
- MEASURED 2026-11-23: `<long_jobs>` already tells the coder to block on a
  heavy run with `mix gatehouse.heavy wait ID` and leave the proof to the
  runner's gate (`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:35`), and the golden test pins exactly three
  tagged blocks
  (`packages/lagrange_loop/test/lagrange/loop/coder_prompt_test.exs:193`).
  A fourth block would break `coding-loop/FR-483/S2`, so the new text goes
  in the opening paragraph.
- MEASURED 2026-11-23: `accept-the-test-edits-a-change-declares` is
  approved on `origin/main` (`verification/FR-1389`, `verification/FR-1390`).

## Decisions

### D1. The prompt text (`coding-loop/FR-777`)

The sentence at `packages/lagrange_loop/lib/lagrange/loop/prompt.ex:18` to `:20` ("When the task cannot be done in
this checkout, because another change has not landed, a step needs a
person, or a machine is missing, set `blocked` to that blocker and change
nothing.") is replaced by four sentences, rendered on the opening
paragraph's line, before "Before you end a task's turn":

1. When the task cannot be done in this checkout, change nothing and set
   `blocked` to an object with its `kind`, the task or change it waits
   `on`, and its `evidence`: the command you ran and the line of its
   output, or the file and line you read.
2. `kind` is one of four: `waits_on_task` (an earlier task of this change,
   named in `on`, is not on this branch), `waits_on_change` (another
   change, named in `on`, has not landed), `needs_person` (a step only a
   person may take) or `missing_machine` (a host, device or service this
   checkout cannot reach).
3. The runner waits by itself on `waits_on_task` and `waits_on_change` and
   asks a person only for `needs_person` and `missing_machine`.
4. These are never blockers: a gate queued behind another run (block on it
   with `mix gatehouse.heavy wait ID`, or end the turn and leave the proof
   to the runner's gate), a test result you have not seen (the runner's
   check is the proof), and an edit to a test file that this change's tasks
   or contract declare (`test_integrity` accepts it).

The words `mix precommit`, `mix prepush` and `mix gatehouse.run` stay out
of the prompt, as `coding-loop/FR-480/S1` requires. The tagged blocks are
unchanged.

### D2. The schema (`coding-loop/FR-778`)

```
"blocked" => %{
  "type" => "object",
  "properties" => %{
    "kind" => %{"enum" => ["waits_on_task", "waits_on_change", "needs_person", "missing_machine"]},
    "on" => %{"type" => "string"},
    "evidence" => %{"type" => "string"},
    "text" => %{"type" => "string"}
  },
  "required" => ["kind", "evidence"]
}
```

`Runner.blocked/1` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2729`) returns `%{kind, on, evidence,
text}`. A string, from a session started before the change or a resumed
one, becomes `%{kind: "unclassified", text: STRING}` and parks as today:
the user rule keeps an old note working.

### D3. Routes (`coding-loop/FR-779`)

| kind | route |
|---|---|
| `waits_on_task` | hold `after:ON` of `coding-loop/FR-766` |
| `waits_on_change` | hold `change:ON`, lifted when the named change's archive commit or its landed branch is on the base |
| `needs_person` | ask `blocked: task ID: needs_person: TEXT (evidence: EVIDENCE)` |
| `missing_machine` | ask `blocked: task ID: missing_machine: TEXT (evidence: EVIDENCE)` |
| `unclassified` | today's ask |

The `verdict` event of the park or hold carries `blocked_kind`, and the
day rows of `metrics --days N --json` gain `blocked`, a count per kind.
Until FR-766 lands, `waits_on_task` parks as an ask with its kind, so the
route is safe to ship first.

### D4. A note that is not a blocker goes back once (`coding-loop/FR-780`)

Before routing, the runner checks the note, first match wins:

1. `evidence` empty or missing: resume with "a blocked note names its
   evidence: the command and its output line, or the file and line".
2. `evidence` matches the queued-gate words (`gatehouse.heavy`, `queued
   behind`, `heavy_run`, `waiting for a seat`): no resume and no park; the
   turn is judged as finished and the runner's gate runs on the tree.
3. `kind` `needs_person` and `evidence` names `test_integrity` and a test
   file that the change's `tasks.md` or `contract.yaml` names: resume with
   "`test_integrity` accepts a test edit this change declares
   (`verification/FR-1389`): make the edit and end the turn".
4. `kind` `waits_on_task` and the named task's commit is on the branch:
   resume with "task ON is on this branch at SHA".

A resume is one per task run; the same note again parks as an ask that
quotes the rule. Rejected: refusing the note outright (the user rule: the
coder may be right, and a second identical note reaches a person).

## Prompt-regression test plan

All in `packages/lagrange_loop/test/lagrange/loop/coder_prompt_test.exs`
unless named:

- The golden file `test/fixtures/loop/prompts/coder_system.txt` is
  regenerated with D1's text; `coding-loop/FR-483/S1` keeps pinning it
  byte for byte.
- `coding-loop/FR-777/S1` pins, in the rendered system prompt: "set
  `blocked` to an object with its `kind`"; each of `waits_on_task`,
  `waits_on_change`, `needs_person`, `missing_machine`; "The runner waits by
  itself on `waits_on_task` and `waits_on_change` and asks a person only
  for `needs_person` and `missing_machine`"; "These are never blockers: a
  gate queued behind another run"; "an edit to a test file that this
  change's tasks or contract declare"; and refutes "set `blocked` to that
  blocker".
- `coding-loop/FR-777/S2` keeps the guards: exactly three tagged blocks
  (the FR-483/S2 regex), and, outside `Bad:` lines, no `mix precommit`, no
  `mix prepush`, no `mix gatehouse.run`; "the runner's check after the turn
  is the task's proof" still present.
- `coding-loop/FR-778/S1` pins the schema map of D2.
- The loop branch of `lagrange-lane-protocol` states the same four
  sentences; a new `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_protocol_blocked_test.exs`
  pins sentence 4 there.

## Risks / Trade-offs

- The opening paragraph grows by about 900 bytes (estimated) in the cached prefix of
  every session; one cache write per prompt revision.
- Rule 2 of D4 reads words; a coder that hides a real blocker behind them
  gets its gate run, which is the proof either way.
