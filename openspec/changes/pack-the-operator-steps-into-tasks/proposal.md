## Why

Agents and the orchestrator keep losing time on operator steps that are
correct only with the right flags and environment, and every lesson written
as a rule in the lane skill is a rule someone forgets. On 2026-11-12 the
same mistakes recurred: a 300-character export line before each server call
of the loop, a run that died with its shell, a truncated `inbox` and a RUN id
dug out of `log`, `approve` printing "approved X" and committing nothing, a
commit of an approved `contract.yaml` without `Approved-By:` that failed the
whole prepush, a fresh worktree without `deps.get` or `npm ci`, a requirement
number picked by hand (FR-310 twice), `priority` commits written into the
server checkout and lost when the watch moved it, and a six-step landing by
hand. Each is a task that can do or refuse the step. This change packs them
into documented tasks, so the skill and usage rules keep one line per tool
and only the rules that need judgement.

## What Changes

Each item names the existing task checked first.

- **Host wrapper** (`deployment/FR-352`). A host-installed `lagrange-loop
  REPO ARGS...` sources `~/.config/lagrange/loop.env` and the repository's
  env file and sets `PATH`, `MIX_ENV` and `LAGRANGE_LOOP_HOST`. Today the
  unit gets these from `Lagrange.Loop.ServiceUnit` (`service_unit.ex:6`,
  `:35`) and a person types them; the `loop_host` role
  (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml`)
  installs the wrapper beside the checkout.
- **Detached run** (`coding-loop/FR-330`). `mix lagrange.loop run CHANGE
  --detach` and `restart CHANGE` extend the `run` clause
  (`lagrange.loop.ex:106-111`) and start the run as a `systemd-run --user`
  unit with the repository env, reusing the unit environment of
  `ServiceUnit`; the run no longer dies with a shell, and a killed
  foreground run is not recorded as a failed loop.
- **Full inbox** (`coding-loop/FR-331`). `inbox --for ADDRESSEE --full`
  extends `inbox/0` (`lagrange.loop.ex:330-348`): the whole ask text and the
  RUN id `answer` takes. The command is slow (more than 120 s on the server
  on 2026-11-12); the task records its wall time as `MEASURED` and gets a
  ceiling.
- **Priority and approve land where the base moves** (`coding-loop/FR-332`).
  `priority` (`priority.ex:16-50`, `lagrange.loop.ex:318-326`) and `approve`
  from the loop CLI no longer leave bare commits in the detached server
  checkout. The result lands on the mirror's base through
  `Lagrange.Loop.Land` or lives in loop state, and the command says which.
  The subject always names the change (`coding-loop/FR-333`): the fallback
  "Set the priority of a change" (`priority.ex:56-57`) goes.
- **Approve says what happened** (`verification/FR-1193`).
  `mix gatehouse.openspec.approve` (`gatehouse.openspec.approve.ex:101-102`)
  says "already approved, nothing to commit" instead of "approved X" when
  nothing changed, and names an unarchived dependency that blocks a batch
  commit.
- **Commit of a read-only path** (`verification/FR-1194`). A new
  `mix gatehouse.openspec.commit_readonly`; `task_commit` is per task and
  does not fit. It adds `Approved-By: person|orchestrator` and refuses a
  commit across several change directories.
- **Worktree helper** (`verification/FR-1195`). A new
  `mix gatehouse.worktree NAME --from SHA`; no task creates worktrees today.
- **Next requirement id**: already `mix gatehouse.openspec.id_next
  CAPABILITY [--peek]` (`gatehouse.openspec.id_next.ex:11-14`); nothing is
  added. The lane skill already names it.
- **Landing** (`coding-loop/FR-334`). `mix lagrange.loop land BRANCH...
  --batch NAME` merges the lane branches into a batch, runs the host prepush,
  imports the pass (`gatehouse.passed.import`) and pushes main. `Land.land/5`
  exists (`land.ex:28`) for one branch and has no CLI caller.
- **Gaps found by the 2026-11-13 audit** (`coding-loop/FR-341` to `343`, `deployment/FR-355`): `lagrange.loop stop LOOP`; `answer` resumes the run itself; `lagrange.loop holds`, every hold with the command that lifts it; `host.forward_log`, the mirror post-receive forward log. Changes to existing commands are in the draft `unify-the-platform-command-line` (linked both ways); the fast read-only `inbox` is its `coding-loop/FR-335`, and task 2.1 here depends on it.
- **Gate alias**: not duplicated. `gatehouse.run GATE` running a product
  alias and recording its pass is the draft
  `record-a-pass-from-a-products-own-prepush` (`testing/FR-1226` to `1228`);
  this change links it.
- **Skill and usage rules**: when each task lands, the matching rule in
  `lagrange-lane-protocol` and `packages/gatehouse/usage-rules.md` becomes
  one line "use `mix X`". Rules that need judgement stay: no ticks in a draft
  change, hand back when the gate slot is busy, stop after hand-back, never
  cite an unread script. A line naming a task is added only in the task that
  adds the task (the `prompt_names` check fails otherwise).

## Impact

Apps: `lagrange_loop`, `lagrange_host`, `gatehouse`, `gatehouse_openspec`.
Capabilities: `coding-loop`, `verification`, `deployment`. Depends on
`record-a-pass-from-a-products-own-prepush` for the gate alias only; related draft `unify-the-platform-command-line`.

## Consumers

- `packages/lagrange_host/priv/ansible/roles/loop_host` (the server operator and the orchestrator): one wrapper replaces the export line.
  Cost: one installed script per host and one converge.
  Escape hatch: export the variables by hand as today.
- Every lane agent in RESHER, Reelsberry and Axonn: `commit_readonly`, `worktree`, `approve` and `land` replace remembered flags.
  Cost: four tasks to keep documented and tested.
  Escape hatch: plain `git` and the existing tasks stay valid.
