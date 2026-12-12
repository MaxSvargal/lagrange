## Why

The owner, 2026-11-28 (translated): "Automate the steward. What else do the
loops need to run automatically and autonomously? Apply it."

Evidence (orchestrator, 2026-11-28):

- The steward timer runs every 5 minutes on 130 (`lagrange-steward.timer`,
  the policy `/etc/lagrange/steward.exs` from the dev-server-host inventory:
  answer-overflow with the options continue, split and rewrite; rerun on
  `classified`; land; converge `loop_host`; deploy RESHER staging). A dry run
  in `~/loops/lagrange` (`mix lagrange.loop steward --dry-run`, read only)
  says "shadow pass: 0 would act, 0 would escalate, 0 would fail, 224
  skipped", each overflow ask "skip; why: done earlier: escalated", and
  "today's steward digest lists 24 escalation(s)". Meanwhile `mix
  lagrange.loop inbox` holds 673 orchestrator asks in Lagrange and 188 in
  RESHER: the steward answers none of them.
- The asks are mostly base conflicts (answer: merge main and commit again),
  waits on an earlier task of the same change, harness faults whose cause was
  fixed since, asks whose run can no longer take an answer, and overflows.
  The lanes lginbox2-1128 and rsinbox2-1128 classified them by hand
  (`~/lanes/lginbox2-1128-answers.tsv`, 51 rows, and
  `~/lanes/rsinbox2-1128-answers.tsv`, 110 rows).
- The RESHER loop's second account (row dev2) ran 43 sessions since 11-23
  that all ended "Not logged in" with no output, and nothing alerted: the
  preflight does not tell a never-signed-in account directory from a spent
  quota.
- Lane worktrees kept `_build` and `deps` (0.5 to 2 GB each, 19 GB) and took
  130's disk to 97%; the orchestrator's stopgap is `~/lanes/.lanesweep.sh`,
  run by its lane launcher.

Why the steward skips and escalates. The two overflow entries match every
orchestrator ask (`trigger: [row: "ask", addressee: "orchestrator"]`) and
answer by `options`, so the steward asks a model to choose; the host has no
model runner, `choose/3` returns "no model runner for the steward on this
host" (`packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex:119`),
and the steward escalates the ask and records its key as done
(`packages/lagrange_loop/lib/lagrange/loop/steward.ex:795`). Every later pass
skips a done key, and a shadow pass says so as "done earlier: escalated"
(`packages/lagrange_loop/lib/lagrange/loop/steward.ex:379`). The dry run is
not a mode the timer is stuck in: `--dry-run` is the shadow pass, and the
live timer acts; it simply has no entry that can answer without a model. No
entry kind could answer by reading the ask, and there was no promotion from
shadow to live: an entry was live from the moment the policy listed it.

The preflight reads a CLI sign-in only through `auth_status/1`, and the pool
learns of a missing sign-in only from a turn that already ran
(`packages/lagrange_loop/lib/lagrange/loop/accounts.ex:127`), so an account
directory that was never signed in keeps taking turns that end in "Not
logged in".

## Evidence

Measured by the orchestrator on 2026-12-06, steward on loop host 130, 24 hours:
146 passes of 288 scheduled (5-minute timer), 23 answers (19 Lagrange
`base_conflict`, 4 RESHER `harness_fixed`), 34 escalations, 32 of them "rule
base_conflict answered run X 2 times; the orchestrator decides its next ask",
29 skips (the runner decided first) and 5 errors ("item is addressed to the
person, so the orchestrator may not..."). The rules answer; the `per_run` cap
of 2 then hands the same run back to the orchestrator because the conflict
recurs on `tasks.md` (see `register-every-merge-driver-in-train-and-loop-clones`).
The skipped passes and the person-addressed errors are taken by the drafts
`run-each-steward-pass-on-a-prebuilt-tree` and `address-machine-causes-to-the-steward`.

## What Changes

- **Steward ask rules.** A policy entry with `action: :answer` and
  `limits: [rule: NAME]` answers an open orchestrator ask by a written rule,
  no model: `base_conflict`, `waits_on_task`, `harness_fixed` and `overflow`
  (continue when the rest's estimate fits a new session's soft share, split
  when it does not). A new action `:close` with `rule: "no_answer"` closes an
  ask whose run can no longer take an answer (its change archived, or its task
  ticked on main) and withdraws the run. Each rule answers a run at most
  `per_run` times (2), and all rules together at most `answers_per_day` (60)
  a day, a new policy cap.
- **Promotion.** A rule entry's first live pass decides in shadow; the next
  pass after one that decided at least one ask with no failure makes it live,
  with a `promoted` escalation in the digest. A changed entry starts over. A
  failed trial keeps it in shadow and escalates once.
- **Answers in the ask's repository.** The host answers and closes through
  `Lagrange.Loop.Decide` in the row's own root, not through `mix
  lagrange.loop answer` in the steward's checkout.
- **Sign-in versus quota.** An account directory holding the CLI's
  `.claude.json` and no `.credentials.json` has no sign-in: the preflight
  says so, the pool schedules no turn on it, and the health pass raises an
  `account:no_sign_in:DIR` alert. An account with a standing usage-limit hold
  is `quota` with its reset time and gets an `account:quota:DIR` alert.
- **Worktree sweep.** A `loop_host` user timer runs `mix lagrange.loop sweep`
  every 30 minutes over the lane, train and loop worktree roots and drops the
  `_build` and `deps` of each worktree quiet for 3 hours with no process of
  the account inside and no live run holding it; never a source file or a
  branch. It replaces `~/lanes/.lanesweep.sh`. The health pass alerts on a
  path under 10% free (`disk:PATH`).

- **A heavy check on a seat is authorised by standing rule**
  (`coding-loop/FR-10016`, hotfixed 2026-12-13 from the RESHER asks of
  runs 207 task 3.2 and 203 task 5.1, "needs_person: authorise a heavy
  prepush measurement / a compiled test build on a seat"). The seats route
  heavy work, so no person authorises it: the `heavy_seat` rule answers such
  an ask with how the check reaches a seat, and skips any ask that names a
  deploy, a converge, root, a secret, a contract, a push or a landing.
- **A lane answers through the loop command wrapper**
  (`deployment/FR-9177`, hotfixed 2026-12-13). Lanes run as their own
  accounts (dev1bel, dev3bel), which the loop database's peer authentication
  refuses, so `mix lagrange.loop answer` in a lane records nothing. The
  `loop_host` role gives each account of `lagrange_loop_lane_answerers` one
  sudoers line for `lagrange-loopops` (`deployment/FR-1521`), which runs a
  lane's `answer`, `status` and `inbox`, and nothing else, as the loop owner:
  `sudo -n lagrange-loopops REPO answer RUN TEXT`. No secret is added.

## Policy rows the host inventory needs

The orchestrator adds these to `lagrange_steward_policy` in dev-server-host
(this lane does not edit the inventory); they replace the two
`answer-overflow-*` entries, which escalate every ask:

```elixir
caps: [turns_per_day: 40, tokens_per_day: 4_000_000, answers_per_day: 60, action_timeout_seconds: 1800],
# for each REPO in ["lagrange", "resher"]:
[id: "base-conflict-REPO", action: :answer, repo: "REPO", trigger: [row: "ask", addressee: "orchestrator"], limits: [rule: "base_conflict"]],
[id: "waits-on-task-REPO", action: :answer, repo: "REPO", trigger: [row: "ask", addressee: "orchestrator"], limits: [rule: "waits_on_task"]],
[id: "harness-fixed-REPO", action: :answer, repo: "REPO", trigger: [row: "ask", addressee: "orchestrator"], limits: [rule: "harness_fixed"]],
[id: "overflow-REPO", action: :answer, repo: "REPO", trigger: [row: "ask", addressee: "orchestrator"], limits: [rule: "overflow"]],
[id: "no-answer-REPO", action: :close, repo: "REPO", trigger: [row: "ask", addressee: "orchestrator"], limits: [rule: "no_answer"]],
[id: "heavy-seat-REPO", action: :answer, repo: "REPO", trigger: [row: "ask", addressee: "orchestrator"], limits: [rule: "heavy_seat"]],
```

and `lagrange_health_disk_paths: ["/home"]` where the default does not fit, and
`lagrange_loop_lane_answerers: [dev1bel, dev3bel]` on each loop host whose lanes
answer asks.

## Non-Goals

- Answering a wait on another change (`waits_on_change`), the largest group
  of the classified RESHER asks: the rule needs the pin and the other
  repository's task state; a follow-up draft.
- A model runner for the steward's `choose/3`.
- Applying the classified answer files of lginbox2-1128 and rsinbox2-1128.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1653` to `coding-loop/FR-1659` and
  `coding-loop/FR-10016`.
- `deployment`: adds `deployment/FR-1622` and `deployment/FR-9177`.

## Impact

`lagrange_loop`: `Lagrange.Loop.Steward`, `Steward.AskRules`,
`Steward.Policy`, `Steward.Budget`, `Steward.HostActions`, `Steward.Shadow`,
`Steward.Actions`, `Lagrange.Loop.AccountState`, `Accounts`, `Preflight`,
`Runner`, `HealthPass`, `WorktreeSweep` and the `health` and `sweep` verbs of
`mix lagrange.loop`. `lagrange_host`: the `loop_host` role's
`worktree_sweep.yml`, its timer and service, the health service's
`--disk`, and the lane answer route: `lane_answer.yml`, `loopops.yml`,
`lane-answer.sudoers.j2` and `lagrange-loopops`.
