## Context

The coder ends a blocked turn with a `blocked` object (`coding-loop/FR-778`). `Blocked.ask/2` builds `blocked: task ID: KIND: TEXT (evidence: EVIDENCE)` for `needs_person` and `missing_machine`, and the run parks on an ask to the person. The steward reads ask rows of the verdict stream and decides them by `AskRules.decide/4` under policy entries whose `limits` carry `rule` and `per_run` (`coding-loop/FR-1653`); a new entry decides in shadow first (`coding-loop/FR-1655`). The steward calls `Decide.decide/4` with `by: :orchestrator`, which `Decide.valid/3` refuses on a person item. `Lagrange.Loop.Steward.Deny` holds the fixed deny list (`coding-loop/FR-368`).

## Decisions

### D1. The step is the coder's word, not a text match

`Blocked.read/1` keeps `step` when it is `build` or `check`, else nil. `Blocked.ask/2` appends `; step: STEP` inside the evidence parentheses when it is set, so the ask of `coding-loop/FR-779` stays the same for a note without it. The closing note schema lists `step` as optional, and the prompt's blocked paragraph adds one sentence: set `step` to `check` when the task's code is done in this checkout and only its check needs another host, a person, a deploy, real model calls, money, a multi-day measurement or another repository; set `build` when code is still to be written anywhere.

### D2. The rule and its guards

`AskRules.rule("deferred_check", ...)` matches `blocked: task ID: KIND: TEXT (evidence: EVIDENCE; step: check)` with KIND `needs_person` or `missing_machine`, and answers with the entry's `answer` text. It gives nil, so the ask stays with the person, when: the ask has no `step: check`; the run's `blocked` event names an `on`; `Deny` denies the run's change; or the text or evidence holds a word of `Deny`'s production or sensitive lists. Every guard fails toward the person.

### D3. A standing answer in a person's name

A `deferred_check` entry must carry `given_by`, the person whose standing answer it is; `Policy` refuses the entry without it. The steward then decides with `by: {:standing, given_by, entry_id}`, which `Decide.valid/3` accepts on a person item and records as decided by `given_by` with the surface `standing:ENTRY`. No other rule may pass that `by`.

### D4. How the work divides

`tell-the-coder-what-is-not-a-blocker` keeps non-blockers out of asks on the prompt side: a queued gate, an unseen test result and a declared test edit never park. `address-machine-causes-to-the-steward` runs the runner's machine checks before a person park; a park they name gets a machine kind and never reaches `deferred_check`. This change answers what is left: real blockers whose only missing step is a check elsewhere.

## Risks / Trade-offs

- A coder that marks code still to write as `check` gets told to tick the task. The runner's gate after the turn still runs the task's focused tests in this checkout, and the deferred line names the check for review.
- A deny word in a harmless ask sends it to the person; that costs a hand answer, not harm.

## Migration Plan

Add a `deferred_check` entry with `answer` and `given_by` to the host's steward policy; it starts in shadow.

## Open Questions

None.

## Forward review

### Related changes

- `let-the-steward-answer-the-common-asks` (`coding-loop/FR-1653` to `FR-1656`): the rule frame, shadow and repository this draft extends with one rule.
- `tell-the-coder-what-is-not-a-blocker` (`coding-loop/FR-777` to `FR-780`): the note's shape this draft adds `step` to.
- `address-machine-causes-to-the-steward` (`coding-loop/FR-2061`, `FR-2062`): machine causes leave the person route first.

### Options

Two-way door: matching the standing answer's words in the ask text instead of a `step` field: rejected, an ask about code that belongs in another repository reads like one about a check there.

### Load and time budget

One regex and one deny check per open ask per steward pass.

### Complexity

O(open asks) per pass.

### Resource bounds

`per_run` of the entry bounds the answers per run, as for the other rules.

### Recursion and re-entry

A run answered by the rule that parks again with the same ask gets at most `per_run` answers, then stays with the person.

### Failure and degraded mode

A guard that cannot read its input gives nil and the ask stays with the person.

### Security and tenancy

The fixed deny list guards production, money, tenants and security; a policy cannot widen what the rule answers past it.

### Public interface

The note's `step` field, the ask suffix `; step: check`, the rule name `deferred_check`, the entry limit `given_by`, the surface `standing:ENTRY`.

### Observability

The decision's surface `standing:ENTRY`; the `verdict` event's `blocked_step`; the steward's shadow trials.

### Second and third step

Archive lists a change's `## Deferred checks` lines to the person; a check host runs the ones it can.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/blocked.ex:84`,
`packages/lagrange_loop/lib/lagrange/loop/decide.ex:327`,
`packages/lagrange_loop/lib/lagrange/loop/steward/ask_rules.ex:21`,
`packages/lagrange_loop/lib/lagrange/loop/steward/deny.ex:18`.
