## Context

The loop reviews a converged change in one read-only turn. `Lagrange.Loop.Finish.prompt/3` builds the prompt from the change's paths and its diff against the base, cut at 60 000 bytes; `Lagrange.Loop.Reviewer` asks for a JSON verdict `pass`, `block` or `unknown` with findings; the runner archives on `pass`, sends `block` to a repair run and parks after `review_rounds` rounds. A lane review follows the `lagrange-reviewer` skill. A task commit, in a lane or by the runner, goes through `Gatehouse.OpenSpec.TaskCommit`, which refuses a ticked task without its two record lines. None of the three asks about access.

## Evidence

Read 2026-11-28 on Lagrange `origin/main` `7df7cf1c9` and RESHER `origin/main` `f334af30` (escape analysis rsescape-1128):

- Lines 40 to 49 of `packages/lagrange_loop/lib/lagrange/loop/finish.ex`: the whole reviewer prompt. Line 43 is the blocking rule: "a scenario not met, behaviour nobody approved, a test that does not test what it names".
- Lines 18 to 23 of `packages/lagrange_loop/lib/lagrange/loop/reviewer.ex`: the system prompt; lines 25 to 46 the verdict schema (`verdict`, `findings` with `blocking`, `summary`).
- Lines 825 to 829 of `packages/lagrange_loop/lib/lagrange/loop/runner.ex`: the reviewer is called with `Finish.prompt/3` only. Lines 846 to 847: a `pass` archives, whatever its findings say.
- Line 105 of `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-reviewer/SKILL.md`: "anything touching tenant isolation, money, security or lost data" is an escalation item; lines 49 to 51 the task record check; lines 69 to 71 the only test rule.
- Lines 240 to 255 of `packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex`: `evidence/1` checks that each record line is present, never what it names. Line 266 of `packages/lagrange_loop/lib/lagrange/loop/worktree.ex`: the runner commits through the same `TaskCommit.commit/5`.
- `packages/gatehouse/lib/mix/tasks/gatehouse.review.ex`: the report of `review-each-diff` (sources blast, affected, mutants, scope; it exits 0 whatever it finds). No caller in `packages/lagrange_loop/lib`.
- resher@be9d666d9bb1668006dc87638d16763e5aba43fb: the department reference fix. resher@f334af3038be9957ffcf9d966800c3e0caf0a377:openspec/changes/archive/2026-11-15-10-create-company-structure-and-accounting-policy/tasks.md:90: the introducing task's Fault-injection line, with no reference fault.
- resher@3f93ec3f6a1b0f4443550003508636908e80b3f1: the systemic reference fix, 12 guards before and 58 references in 32 resources after.
- resher@416594f5233529b966eb5211e4a222b3808ee135: a read compared a missing argument with `nil`; resher@f334af3038be9957ffcf9d966800c3e0caf0a377:test/resher/access/preparations_without_argument_test.exs:17 is the test that would have been asked for.
- resher@dfdac90915ef00b51b128f4cfd9e845179e30221: the content policy built from the superseded SCR-017 instead of the decided SCR-004.
- RESHER test counts at `f334af30` (rsescape-1128 tests notes): 205 of 509 test files call Ash with `authorize?: false`, some on the action under test (resher@f334af3038be9957ffcf9d966800c3e0caf0a377:test/resher/files/owner_access_test.exs:404 passes an actor and turns authorization off); about half of a six-file sample run the user's action as the platform operator (resher@f334af3038be9957ffcf9d966800c3e0caf0a377:test/resher/accounts/invitation_test.exs:56). 545 of 2076 Fault-injection lines name an access, actor or tenant fault.

## Goals / Non-Goals

Goals: a loop or lane review cannot pass a change that touches a policy, a tenant relation, a filter argument or an SCR without an answer per subject; a task that touches access cannot be committed with a Fault-injection line that names no access fault; the reviewer sees what `mix gatehouse.review` already computes. Non-Goals: deriving the tests (`verification/FR-1588` to `FR-1590`); mutating policies; a lib source rule.

## Decisions

### D1. The subjects come from the diff, the answers from the reviewer (`coding-loop/FR-1630`)

A new internal module `Lagrange.Loop.AccessSubjects` reads the diff against the base and the files it touches, and lists:

- `policy`: each policy or `access do` rule a touched lib file adds or changes (a hunk inside `policies do`, `access do`, or a module that `use`s `Ash.Policy.Check` or `Ash.Policy.SimpleCheck`);
- `relation`: each `belongs_to` added or changed on a resource with multitenancy, and each `argument NAME, :uuid` on a create or update of such a resource;
- `argument`: each argument of a read action that is optional or that a touched preparation reads through `Ash.Query.get_argument/2`;
- `bypass`: each added `authorize?: false`, `%PlatformOperator{}`-style operator struct or configured system actor in a touched test or lib file; the product names its operator modules under `review: [operators: [...]]`;
- `scr`: each `SCR-NNN` the diff or the change's tasks cite, with the `Status:` line of that SCR file at HEAD.

The prompt lists the subjects under five checklist items. Static listing is cheap and over-reports; the reviewer answers `n/a` with a reason for a subject that does not apply, so a false subject costs one line. The schema gains `checklist: [{item, subject, answer: met|missing|n/a, evidence}]`, where `evidence` names the test file and line for `met`. The runner adds one blocking finding per `missing` answer, and per listed subject with no answer, before it reads the verdict: a `pass` with such a finding is handled as `block`. A `scr` subject whose status is not `accepted` is listed as `missing` without asking.

Alternative: put the checklist in the prompt text only. Rejected: a model can answer `pass` and skip an item, and nothing would notice; the 11 escapes passed exactly that kind of open review.

### D2. The access fault of a task record (`coding-loop/FR-1631`)

`TaskCommit` already reads the staged `tasks.md` and the staged file list. Beside `evidence/1`, a new check reads the staged diff's files: when one of them is a lib file holding `policies do`, `access do`, `multitenancy do` or a tenant attribute, or a policy check module, each ticked task of the commit must have a `Fault-injection:` line holding one of the access words. Default words: `policy`, `authorize_if`, `forbid_if`, `forbid_unless`, `actor`, `tenant`, `another tenant`, `other tenant`, `foreign`, `role`, `permission`, `Forbidden`, `authorize?`, `operator`, `without argument`, `nil`. A product appends to the list under `tasks: [access_faults: [...]]` in `.gatehouse.exs`; RESHER, whose task text is Russian, adds its own stems there. The refusal names the task, the touched file and the words. `{no-access-fault: REASON}` on the task line exempts it; the runner lists each exempt task with its reason in the reviewer's prompt under the `policy` item.

### D3. The review report in the prompt (`coding-loop/FR-1632`)

The runner calls `Gatehouse.Review` in process with the change's base and name and the `review: [sources:]` of the product's settings, as `mix gatehouse.review --format markdown` would, before the reviewer's turn, under a bound of 120 s. The report is cut at 20 000 bytes and placed after the checklist and before the diff; the diff keeps its 60 000-byte bound. A report that raises, exits non-zero or passes the bound is replaced by one line naming that, and the review goes on: the report informs a review and never blocks one (`review-each-diff` keeps it non-blocking). The lane skill runs `mix gatehouse.review --base BASE --change CHANGE` in its section 2 and reads it before the diff.

### D4. The skill

`lagrange-reviewer` SKILL.md section 1 check 5 names the access-fault rule (the command decides it); section 2 gains the five checklist items as blocking findings; section 3's route table sends a `missing` item back to the lane or a repair run. Tenant isolation stays an escalation item: the checklist finds the missing test, the person still decides an isolation question the specs do not answer.

## Risks / Trade-offs

- [The static subject list over-reports, for example every `nil` word in a refused task.] An `n/a` answer with a reason is cheap; a missing answer blocks. The word list is a floor, not a judge: the reviewer checks that the named fault is real.
- [A product in another language names its faults in its own words.] The list is extended per product; until it is, a Russian task fails closed and names the words to add.
- [The review report lengthens the prompt.] 20 000 bytes, after the checklist; the 60 000-byte diff bound stays.
- [More repair rounds.] A `missing` answer costs a repair round where it finds a missing test; that is the escape it prevents.

## Migration Plan

1. Land the subject list, the schema field and the runner branch, with the checklist in the prompt.
2. Land the task-record rule with the default words; RESHER adds its stems in its own `.gatehouse.exs` before it moves its pin past this change.
3. Land the report in the prompt, then the skill text.

Rollback: each step is one module or one branch; removing the checklist field returns the old verdict handling.
