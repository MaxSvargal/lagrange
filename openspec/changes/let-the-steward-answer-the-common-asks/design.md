## Context

The steward acts on stream rows by the entries of an owner-written policy.
Its only answer kinds were a fixed `answer` text and a model choice among
`options`; the host has no model runner, so every orchestrator ask the
overflow entries matched was escalated once and then skipped as done. The
proposal states the cause with its citations.

## Goals / Non-Goals

Goals: the five common ask kinds answered or closed without a model, inside
caps; a rule earns its live mode; an account with no sign-in is told from a
spent quota; quiet worktrees lose their build caches by a role timer.

Non-goals: see the proposal.

## Decisions

### D1. A rule is a policy entry, not a flag

A rule entry is an ordinary `allow` entry with `limits: [rule: NAME]` (and
an optional `per_run`). The policy refuses an unknown rule, a rule on an
action other than `:answer` or `:close`, and a `:close` with no rule. One
entry per rule and repository keeps each rule's caps, backoff, thrash stop
and digest lines its own. Rejected: one `:rules` entry naming several rules,
which would share one backoff and one per-run count.

### D2. The rule reads the ask text, the stream and main

`Lagrange.Loop.Steward.AskRules.decide/4` reads only the ask row, the later
rows of the stream and the steward's checkout at main (`git show` of the
change's `tasks.md`, `git ls-tree` of the archive). Each rule returns an
answer text, a close reason or nil; nil is a silent skip in a live pass and
a `skip` row in a shadow pass. Every answer text ends with `(steward rule
NAME)` so a reader of the ask sees who answered.

- `base_conflict`: "the base B moved and conflicts with branch X in: P":
  merge B (the ref, not a sha) into X, resolve P, commit again.
- `waits_on_task`: "blocked: task T: ..." naming an earlier task E of the
  same change: E open on main means make no edit and end the turn; E ticked
  on main means merge main and go on with T.
- `harness_fixed`: an ask of a harness fault ("the gate failed and named no
  step", "the machine failed the gate (") with a later passed verdict row of
  the same repository: run the check again unchanged.
- `overflow`: "the rest's estimate N does not fit S tokens": continue when
  N <= S, else split the rest into subtasks under S; "(the rest fits"
  continues.
- `no_answer` (close): the change is archived on main, or the asking task is
  ticked on main.

An ask counts only while it is open: no later `closed` row and no later ask
of its run.

### D3. Caps

Each rule entry answers one run at most `per_run` times (default 2), then
escalates "per run"; all rule answers and closes of a day stop at the
policy cap `answers_per_day` (default 60) with one `budget` escalation a
day. The existing `turns_per_day` and `tokens_per_day` still apply.

### D4. Promotion

State `rules.ID` holds the entry's signature (a hash of action, repository,
trigger and limits), the asks its trial decided and `live` once promoted. A
live pass with no `live` for the entry decides through `Shadow` (a trial),
records the asks it decided and saves. The next live pass promotes an entry
whose trial decided one ask or more and failed none, and escalates
`promoted` once. A failed trial sets `held` and escalates `promotion`. A
changed entry (new signature) starts over. No flag turns a rule live.

### D5. Where the answer lands

The host's `answer/3` and `close/3` call `Lagrange.Loop.Decide.decide/4` on
`{:run, RUN}` in the row's `root` (else the steward's checkout) with `by:
:orchestrator`, `person: "steward"`. A close passes an effect that withdraws
the run with the reason (`Inbox.withdraw_run/3`), so the item closes.

### D6. Sign-in from the account directory

`AccountState.sign_in/1` reads the directory: `.credentials.json` present is
signed in; `.claude.json` without it was never signed in; neither is
unknown (a fresh directory, or one of another Unix user). It asks the CLI
nothing. The pool filters out the never-signed-in accounts before it takes
one; a turn that answers "not signed in" records the state too, and a later
good turn clears it. A spent quota is the existing usage-limit hold of the
account (`limit:DIR`, lifting "itself at" its reset time); the preflight
reports `{:quota, reason, until}` and the runner's status says "quota spent
until T". The states are kept as settings rows `account.state:DIR` for the
health pass.

### D7. The sweep

`Lagrange.Loop.WorktreeSweep.run/2` takes each direct child of a root that
is a git worktree (a `.git` file or directory) with `_build` or `deps`, and
drops both unless: a live run holds it (running or waiting runs' loop
worktrees), a process of the account has its working directory inside it
(read from `/proc/PID/cwd`, which another account's processes do not show),
the directory, its non-cache entries or its git index or HEAD changed within
3 hours, or its lane log `ROOT/NAME.log` moved within 3 hours. Names ending
`-base` and `trainq`, `trainq-*` are kept. A cache that is a symlink is
removed as a link. Roots default to `~/lanes`, `~/trains`, `~/orch` and
`~/loops/_loop/worktrees` (role defaults). The health pass's disk check
reads `df -Pk` of each `--disk` path and alerts under 10% free.

### D8. A heavy check on a seat is a standing authorisation

`heavy_seat` reads the `needs_person` note of a blocked ask ("blocked: task
T: needs_person: TEXT (evidence: ...)") and answers when TEXT asks to
authorise, approve or allow a heavy, prepush, full-suite, compiled or seat
run, and names none of the acts a person keeps (deploy, converge, root,
secrets, contracts, pushes, landings, spending, deletions). The seats already
route heavy work and queue it (`testing/FR-1554`, `deployment/FR-1676`), and a
prepush stays the loop's (`gates/FR-1580`), so the answer tells the coder how
the check reaches a seat and to finish its task. The evidence is not read: it
quotes commands, not the act asked for. Rejected: a model choice per ask,
which the host has no runner for.

### D9. The lane answer route is the operator's wrapper

`lagrange-loopops` (`deployment/FR-1521`) already runs `answer` as the loop
owner, whose database role peer authentication admits, with actor
orchestrator. A lane account gets one sudoers line for that wrapper, and the
wrapper reads `LANES` from its settings: a caller sudo names among them runs
only `status`, `inbox` and `answer`. The wrapper and its settings are
installed when the operator or a lane is set. Rejected: a database password
for the lane accounts, a secret the repository would have to carry or a host
would have to hand out; and a second wrapper, a copy of the first.

## Risks / Trade-offs

- A rule answer is text a later session reads; a wrong answer costs one turn
  and is bounded by `per_run`. The trial pass shows each rule's answers in
  the digest before it goes live.
- `/proc/PID/cwd` misses a process that holds a file open without its
  working directory inside; the 3-hour quiet test covers the usual case.
- The overflow rule trusts the estimate the ask states.

## Evidence

1. `mix lagrange.loop steward --dry-run` in `~/loops/lagrange` on 130
   (orchestrator, 2026-11-28): "shadow pass: 0 would act, 0 would escalate,
   0 would fail, 224 skipped"; overflow asks "skip; why: done earlier:
   escalated".
2. `/etc/lagrange/steward.exs` on 130, lines 4 to 9: both overflow entries
   `trigger: [row: "ask", addressee: "orchestrator"], limits: [options:
   ["continue", "split", "rewrite"]]`.
3. `packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex:119`:
   `choose/3` returns "no model runner for the steward on this host";
   `packages/lagrange_loop/lib/lagrange/loop/steward.ex:795` records the
   escalated key as done; `packages/lagrange_loop/lib/lagrange/loop/steward.ex:379`
   skips it as "done earlier".
4. `~/lanes/lginbox2-1128-answers.tsv` (51 rows) and
   `~/lanes/rsinbox2-1128-answers.tsv` (110 rows): stale asks of ticked
   tasks, waits on unlanded work, merge-main answers, harness reds.
5. `~/lanes/.lanesweep.sh` (orchestrator stopgap, 21 lines): drops `_build`
   and `deps` of `~/lanes` and `~/orch` worktrees quiet 3 h with a quiet lane
   log and no process of the account inside; keeps `*-base`, `trainq*`.
6. `packages/lagrange_loop/lib/lagrange/loop/accounts.ex:127`: the pool
   learns of a missing sign-in only after a turn answered it.
