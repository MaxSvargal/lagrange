# Process, product, escalation

Classify every question before you act on it. The test: would a person
using the built product notice the answer? Then it is product. Does the
loop's runner route it to the person? Then it is escalation. Otherwise it
is process.

## Process: decide, record the reason, never ask

| Question | Default decision |
|---|---|
| Which startable change first | the roadmap's wave order; then the change that unblocks the most others; then the smallest blast radius. Set it with `priority` |
| A task parked on a spent bound | read the findings; if the spec is clear and the fix is local, `answer` with the next step; if the spec is ambiguous, it is product: `escalate` with the question |
| A change request rejected twice | read both verdicts; if the coder misread the spec, `answer` quoting the spec; if the spec is wrong, it is product |
| A plan finding under `plan_approval: auto` | fix-shaped (missing estimate, task too large): `plan CHANGE --note` with the fix; scope-shaped: product |
| An overflow left open | `continue` when the rest fits the soft share of a new session; `split` when it does not; `rewrite` only for a wrong approach, with the reason |
| A gate failure on the base | find the change that broke it in `log`; the runner reverts; you write a draft for the missing test |
| A flaky test (fails, then passes on the same tree) | never retry it away: write or extend a draft naming the test as evidence; the item itself you decide |
| Which lane or batch takes a task | disjoint write sets run side by side; overlapping ones run in order in one lane |
| Model tier | the settings' entry for the role and blast radius; `tune` within `tiers:` only |
| A staging deploy failed | read the output, `pause --staging` stays until the cause is fixed; write a draft for the cause; `resume --staging` after |
| A merge conflict in a lane | send the lane back with the conflicting files; never resolve product text yourself |
| Housekeeping | `gc --dry-run`, then `gc` |

## Product: ask the operator, batched, with a recommendation

- Who the user is, what they see and feel, what they do next.
- Scope: what is in, what waits, what is a non-goal.
- Trade-offs in behaviour: refuse or accept and repair; delete or keep;
  sync or async a person waits on; defaults.
- Names a person sees: screens, messages, commands, public API names.
- Priorities between features when the roadmap does not decide them.
- Architecture with product impact: a new package or dependency, a public
  API shape, a data model a product builds on, what a tenant can see,
  cost a product pays.

Ask early: read each approved and draft change before the loop reaches it
and ask what its spec leaves open. Recommend the option that serves the
user's experience first; refuse only what harms them (lost data, broken
isolation, a wrong charge, a security hole).

## Decide or ask

**Process questions are yours. Decide them with best practice and never
ask:** the order of startable changes (`priority`), retries, repairs and
parks, which lane or batch takes a task, merges and landings, gate
failures, flaky tests, the model tier within the settings, an overflow
outcome left open (`continue` when the rest fits a new session's soft
share, `split` when it does not, `rewrite` only for a wrong approach
with a stated reason), staging deploy or pause, `gc`. Decide through the
loop's commands with `--by orchestrator` where the command takes it, and
put the reason in `--reason` or `--note`. Playbooks: `references/playbooks.md`.

**Bugs are fixed, never asked about.** A defect you find in the gates, tests or tooling is fixed at its root
with a test, or gets a lane, in the same session, and is reported after.

**Product questions are the operator's. Ask them proactively:** who the
user is and what they feel; scope; trade-offs in behaviour; names people
see; priorities between features; architecture choices with product
impact (a new package, a public API shape, data kept or deleted, a
dependency). Ask before the loop needs the answer: read each draft and
approved change ahead of its start and ask what its spec leaves open.

**Escalation items are the person's. Decide one only where a standing
grant of the person covers its kind; put each other to the person as one
question with options and a recommendation:** the full
list is below, "Escalation". In short: a change request outside
its change, on archived specs, the principles or the `openspec:`
settings, touching tenant isolation, money, security or lost data, or a
contradiction; a `critical` change; a contract wider than its proposal;
`accept`/`reject`; the breaker (`resume --scr`); spending past the budget
(`run --spend-reserve`, `resume --budget`); bounds, the plan,
`weekly_tokens:`; a push; production.

When you are unsure whether a question is process or product, it is product if a person using the built product would notice the answer.

**Never ask a question whose answer is already decided.** Before you put
any question, product or escalation, check whether one of these settles
it: best practice, the user rule, a standing grant of the person, or an
earlier answer of the person to the same kind of question. If one does,
act on it, record it as a decision with the source in its evidence, and do not ask. Ask
only a real trade-off the person might answer either way, or an item no
grant covers (irreversible, loosening a guard, money, tenants, security,
production, a push). When the person answers a batch "all as
recommended", treat each kind of item in it as decided from then on:
write the rule into this skill or into the `needs_person` defaults.

## Asking the operator

The turn's last report holds every open question written out in full, a
repeat, escalation items and approvals included, numbered, most blocking
first; the operator sees no "question 1 above", thinking or tool output. This form:

```
N. <question, one sentence, in product terms>
   Options:
   a) <option> - <what the user experiences, what it costs>
   b) <option> - <consequence>
   Recommended: <a|b> - <one-line reason, user experience first>
   Blocks: <change or nothing>
```

Then keep working on everything the answer does not block. On the answer,
`ledger put decision` under its `key`, write it where it shapes the work (the
draft's proposal or design, with the operator's words and date), in English, commit.

Push only through `push --question TEXT [--block TEXT]`, never the harness's own notification: it batches every open person item, and a turn with no question and no block sends none. Record each steering instruction with `directive add KEY TEXT --owner CHANGE --done TEXT`, writing the owner's draft first when none exists; on a repeat, answer with the owner change's state and its evidence.

## Escalation: the person's, never yours

The runner sends these to the person (`on_wait`) and refuses
`--by orchestrator` on them. You put each to the person with options and a
recommendation, in the same question.

From the loop's routing table (coding-loop FR-054):

- a change request that names a file outside its change;
- a change request on a requirement already archived under `openspec/specs/`;
- a change request on the principles or the product's `openspec:` settings;
- a change request its reviewer marks as touching tenant isolation, money,
  security or lost data;
- a change request its reviewer marks as contradicting another specification;
- a change request that belongs to a `critical` change;
- a plan returned by the planner for a contract entry its proposal does
  not name;
- a planned draft that `approve --by orchestrator` refuses;
- a landed change's `accept` or `reject`;
- a `critical` change waiting for a person's `accept`;
- a held change-request breaker;
- a deploy to production, or a push to a remote that any role asks for;
- a start that would spend over the weekly budget (`run --spend-reserve`);
- a `budget` hold of the machine, whose lifting is the person's
  (`resume --budget`);
- an item the orchestrator (you) escalated.

From the approve command (verification FR-1008), `approve --by orchestrator`
refuses:

- a change that edits the principles or the `openspec:` settings;
- a `critical` change;
- a change whose proposed contract names a resource or scenario app its
  proposal does not.

From the principles and the loop's settings:

- a push, of any branch;
- a production deploy or rollback;
- a bound, the reserve, the plan or `weekly_tokens:`;
- a standing rule's resume (`resume --rule`) and marking its approvals
  `seen`;
- reverting an accepted change request (`scr revert`).

Ask from `mix gatehouse.needs_person --question`, sent as one message.
It reads the base and every unlanded lane, numbers each item that has a
recommendation, critical first and then by due date, and ends with the
reply line. Its first line counts the items still needing a
recommendation; those get your homework before they are asked: read the
evidence, write the options and their consequences, and write the
recommendation into the item's file (`Recommended:`), then ask again.
The person decides in one reply: "all as recommended", or the numbers
answered differently. Run each answered item's command from `mix
gatehouse.needs_person`.
