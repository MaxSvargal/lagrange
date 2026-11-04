## Context

`gatehouse` already reads a diff against a base ref (`Gatehouse.ChangedFiles`,
`TestHygiene`'s added lines), runs steps by name with findings as JSON
(`mix gatehouse.step --format json`) and keeps a catch ledger every
worktree shares (`Gatehouse.Catches`). `gatehouse_openspec` already reads a
change's tree and its tasks (`Status`, `PendingGraders`). The four checks
here are diff comparisons over those readers; none needs a new reader.

The rules come from `pawl`, where they ran in bash against `git diff`:
`agent_gamed_tests` (`lib/integrity.sh:81-279`), `agent_touched_frozen`
(`lib/scope.sh:59-65`), the task marker baseline
(`lib/integrity.sh:297-313`, `lib/converge.sh:149-156`) and `pawl_baseline`
(`lib/worktree.sh:103-133`).

## Decisions

- **Refuse an agent, report a person.** Each check asks who is committing.
  `GATEHOUSE_ACTOR=agent` comes from the plugin's `precommit.sh` and from a
  loop's runner; anything else is a person. A person edits contracts, task
  lists and read-only paths by design, so blocking them would push the
  check off. Alternative: block everyone and add a bypass flag. A flag an
  agent can type is no control, so it is rejected.
- **Count assertion lines, not assertions.** A line matching the pattern
  counts once. This is what `pawl` counted and it misses an assertion folded
  into a helper. Parsing the AST would catch more and tie the rule to one
  test framework, so it is left for a later change.
- **A rewritten test needs a source change beside it.** A diff that changes
  an existing test file and no file under `lib/` is refused. A diff that adds a
  new test file is never refused by this clause.
- **The task ledger reads the base ref, not a snapshot.** The base is the
  same ref every other diff rule reads, so a loop and a session agree.
- **Base findings are keyed by step, file, line and message.** A finding on
  both the base and the diff is `at base`. A moved line makes a new key and
  blocks; the cost is a false refusal, not a missed one.

## Reuse record

- `Gatehouse.ChangedFiles` and the added-lines reader in
  `Gatehouse.SourceRules.TestHygiene`.
- `Gatehouse.StepRun` JSON findings for the base comparison.
- `Gatehouse.Catches` for where per-checkout state lives.
- `Gatehouse.OpenSpec.Tree` and the task parser in `Gatehouse.OpenSpec.Status`.

## Risks / Trade-offs

- **The base run costs a second gate run** for each failing step. It runs
  only for steps that failed and is cached per commit.
- **A refactor that moves assertions into helpers** is refused for an agent.
  The finding names the counts; a person commits it, or the agent adds the
  helper's assertions back in place.

## Open Questions

- Should `tick_requires:` be per change level (`level: product` versus
  `platform`) rather than one list?
- Does the `at base` report belong in the catch ledger, so a product sees
  how long a base failure has lived?
