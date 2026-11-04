## Context

The rule check at the finish (`verification/FR-1014`) compares numbers
the gates already have. A refactor needs a behavioural comparison, and
the cheapest inputs are the ones the test suite already produces.

## Decisions

- **Golden master from the suite's own calls.** Writing property
  generators for every public function is work no maintenance draft
  will do. Tracing the suite on the base gives real arguments for free,
  and replaying them on the new build compares results by value.
- **Trace with `:erlang.trace_pattern` and return traces**, started by
  the test kit's ExUnit hook when `GATEHOUSE_BEHAVIOUR_RECORD` names an
  output file, limited to the public functions of modules the diff
  touches, and to `max_calls` per function (default 200). The record
  lives outside the tree and is never committed.
- **Drop what cannot replay.** Values holding processes, references,
  functions or ports cannot be compared across VMs. A call during which
  the product's repo emitted a query depends on data the replay does
  not have. A call whose result differs between two base recordings is
  non-deterministic. Each drop is counted, and `compare` prints the
  share of calls kept, so a refactor proven on 3% of its calls is
  visible as such.
- **The rule must ask for it.** A rule that covers source directories
  without `behaviour: unchanged` would approve an unproven refactor;
  the status check reports such a rule, since only a person edits rules.

## Reuse record

- `lagrange_test_kit`'s ExUnit integration for the hook.
- `--check-rule` (`verification/FR-1014`) for where the comparison runs.

## Risks / Trade-offs

- **A changed error message is a changed result.** That is correct for
  a refactor; a draft that means to change it is not a refactor.
- **Two base runs cost time.** Only checked refactors pay it, and only
  for the touched modules.

## Enforcement

`compare` exits non-zero on a changed result; the rule finding is a
status check finding. Both tested per scenario.

## Open Questions

None.
