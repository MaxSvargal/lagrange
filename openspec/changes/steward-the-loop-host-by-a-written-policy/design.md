## Context

See proposal.md, Why. The grants exist as prose in
`~/.claude/standing-permissions.md` (2026-11-06, items 1 to 5 and later),
and each use is logged by hand in `~/.claude/orchestrator/decisions.tsv`
(747 rows on 2026-11-13). The loop already has pause holds
(`mix lagrange.loop pause [--staging | --unprioritized]`), `metrics`
(`coding-loop/FR-275`), the inbox, and `Lagrange.Loop.Spend` for token
figures. The deterministic reactions are the two drafts this one depends on.

## Goals / Non-Goals

**Goals:** a host actor that acts within written grants at any hour, cannot
reach past them, and shows what it did.

**Non-Goals:** a smarter orchestrator; new grants; production.

## Decisions

- **D1. Policy as data the steward cannot write.** The policy lives at
  `/etc/lagrange/steward.exs`, owned by root, mode 0644, written by the
  `loop_host` role from a host variable the owner commits. Each entry is
  `{action, repo, trigger, limits}`. A constraint in a prompt is a request;
  a constraint in the execution path is a control (agent-loop-safety). So
  the runner, not the model, checks every chosen action against the policy
  and the fixed deny list (D4) before running it. *Alternative:* the
  standing-permissions prose in the prompt. Rejected for the same reason.
- **D2. Deterministic first, model second.** Rule rows (FR-355, FR-364) never
  reach the steward. The steward's model is asked only for a choice the
  policy lists options for (for example an overflow ask: continue, split or
  rewrite), and its answer must be one of them. Commands it runs are verbs
  (`mix lagrange.loop land`, `mix host.converge`, `lagrange-serve`), never
  git sequences.
- **D3. Separate identity, least privilege.** A `lagrange-steward` account
  in the `lagrange-loop` group: read the stream and mirrors, push only
  through the land command's compare-and-swap to the mirror, run
  `lagrange-serve` for staging rows through sudoers lines the role writes,
  no key to any production host. The test: if the steward were fully
  compromised it could reach staging and the mirror's main through gated
  verbs, not production.
- **D4. A deny list in code.** Product behaviour (a change whose contract
  names a product app or whose `blast_radius` is `critical`), money, stock,
  tenants and security (by capability and path lists), production rows,
  a diff that loosens a guard (the readonly and gate-config paths), and
  author = approver. The policy cannot widen it; widening it is a change to
  this code, approved by the owner.
- **D5. Budget enforced by the runner.** Turns and tokens come from the
  session's usage (`Lagrange.Loop.Spend`), summed per UTC day in the
  steward's state; the cap stops the next action. Each action has a
  timeout. Thrash detection: the same action on the same trigger three
  times with no new stream row stops that trigger.
- **D6. Kill switch is a hold.** `pause --steward` writes the same kind of
  hold `pause --staging` does; the runner reads it before every action and
  the unit's `ExecCondition` reads it at start, so a paused steward does not
  start at all.
- **D7. Audit is written by the runner.** An agent's account of what it did
  is not an audit trail. The runner appends the decision-log row (the
  `decisions.tsv` columns: date, session, repo, what, why, evidence, how to
  undo) before and after each action, and a stream row.
- **D8. One digest.** One inbox item keyed `digest:steward:DATE`, revised in
  place (`Inbox.revise/3`), each entry with its trigger and options; one
  alert per hour at most.
- **D9. Metrics from rows.** Asks and their age from `ask` and `closed`
  rows (FR-362); red idle minutes from the alarm's idle windows (FR-356);
  untouched runs are runs whose life has no `answer`, `approve` or command
  event with `actor` person or orchestrator.

## Edge cases

- **Concurrent triggers:** the steward takes one action at a time per
  repository; triggers queue by row id.
- **Host reboot mid-action:** the start row without a result row is
  reported as `lost` in the digest and not retried blindly; the action's
  own idempotence (land's compare-and-swap, converge) makes one retry safe
  where the policy allows it.
- **Stale mirror:** actions read the mirror's refs after a fetch.
- **Partial batch:** landing is the land command's; the steward lands what
  it reports green.
- **Wrong policy:** D1 parse failure allows nothing; D4 holds regardless.
- **Notifications lost:** the digest persists; the dead-man check of
  `coding-loop/FR-356` covers a dead steward too.

## Reuse record

- `~/.claude/standing-permissions.md` and `decisions.tsv`: the grant text
  and the audit columns, turned into the policy and the runner's rows.
- `mix lagrange.loop pause` holds and `status` (`coding-loop/FR-275` area).
- `Lagrange.Loop.Spend` for token figures; `Lagrange.Loop.Inbox.revise/3`
  for the digest.
- The land, converge and serve verbs of the dependency drafts.
- The agent-loop-safety pre-flight: separate identity, least privilege,
  author differs from approver, caps on turns, time and spend, stall
  detection, runner-written ledger, an operator interrupt.

## Risks / Trade-offs

- [The steward lands something bad within its grants] -> it lands only
  green exact trees through the same gates a person uses; the `green` ref
  and nightly full tier still judge main.
- [Escalations pile up unread] -> the digest is one item and its age counts
  in `metrics` and the idle alarm.

## Migration Plan

Run the steward in shadow first: it writes the decision rows it would take
with `shadow: true` and acts on nothing, for one week on staging; then turn
on the actions one entry at a time in the policy.

## Amendment 2026-11-14

### D10. One waiter per chain

The orchestrator is a long chat context, so each wake costs its whole
prefix again (the cache read of that context, not the work). The wake is
therefore the unit to spend rarely. A chain is the batches of one landing
order (`land-a-batch-in-one-command`) on one repository, named by the first
batch's id. The runner creates one waiter process with it. The waiter reads
verdict rows of its batches and decides by rule alone: a red a rule of
`act-on-every-red-verdict-at-once` handles is acted on and not reported; an
ask the policy lists is answered (D2); a green batch with a batch after it
is noted in the digest; the last green batch, or a red no rule or policy
entry covers, sends one alert and the waiter ends when the chain does.
Alternative: a waiter per batch (today's hand pattern). Rejected: each
batch's end is a wake, so a chain of N batches is N wakes at the least.

### D11. Wake figures

A wake is a turn of the orchestrator session that begins with a host event.
The session's turns come from its transcript index and their tokens from
`Lagrange.Loop.Spend` rows keyed by session and turn; a turn whose first
input is a person's message is not a wake. Figures per UTC day and ISO week
extend D9. The floor is a policy value, not code, so the owner sets it.
