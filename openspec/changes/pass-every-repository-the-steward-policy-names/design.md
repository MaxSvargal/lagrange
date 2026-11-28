## Context

See proposal.md, Why. Today one unit start is one call of
`Lagrange.Loop.Steward.pass/1` with `root:` the steward's own checkout. The
pass derives `repo` from the root (`Lagrange.Loop.Steward.Repository.name/1`,
`coding-loop/FR-516`), keeps the stream rows of that repo (`triggers/2`), and
hands the same root to every check and verb:

- the hold `steward` (`Pause.held/1`, by the root's repository name) and the
  digest (`Digest.add/4`, same name);
- the deny list (`Deny.denied/3`) and the author check
  (`Authorship.own_work/4`), which read the root's git history;
- the deploy (`HostActions.deploy/2` -> `Staging.from_verdict/3`), which reads
  the root's `.gatehouse.exs`, checks the commit against the root's `main`,
  keeps `refs/deploy/staging` and the staging hold keyed by the root's path,
  and runs the deploy command in a scratch worktree beside the root
  (`coding-loop/FR-309`, `coding-loop/FR-046`).

So a RESHER row needs a RESHER root for every step, not only a wider filter.
The steward's account has one checkout, of Lagrange, cloned from the dev
server's mirror by the `loop_host` role (`tasks/steward_checkout.yml`). The
mirrors `/srv/git/lagrange.git` and `/srv/git/resher.git` both exist there
(standing permission items 6 and 9).

## Goals / Non-Goals

**Goals:** every repository with a policy entry is judged on each timer
start; each is judged with its own root, so hold, digest, deny list, author
check, deploy command, staging hold, rollback and deploy ref stay that
repository's; the kill switch keeps meaning "the steward stops".

**Non-Goals:** a scheduler across repositories (the run is sequential and
short except for a deploy); per-repository caps; a toolchain for building a
product release in the steward's account (Open Questions, Q2).

## Decisions

- **D1. One run, one pass per repository, in one process.** `mix
  lagrange.loop steward` calls a new `Steward.run/1`, which reads the policy
  once, lists its repositories in the order the policy first names them,
  and calls the existing `pass/1` once per repository with that repository's
  root and name. `pass/1` keeps its contract (one repository, one root), so
  the shadow mode of `coding-loop/FR-497` and the `steward_pass` event of
  `coding-loop/FR-591` (one event per pass, keyed by its root) apply per
  repository unchanged. A policy that does not read gives one pass for the
  home repository, which escalates it as `coding-loop/FR-365/S3` says.
  *Rejected: one pass that reads the rows of every repository named in the
  policy* into one queue. Every check takes one root, so the queue would carry
  a root per candidate and `consider/3` would change in every branch; the
  queue stops at the first `:paused` result, so one repository's hold would
  stop the candidates of the repositories after it, against
  `coding-loop/FR-516`; and the pass's one `steward_pass` event would have no
  one repository to name. *Rejected: one unit and timer per repository*
  (a `lagrange-steward@REPO` template). Two processes would rewrite the one
  state file (`VerdictReact.save!/2` writes it whole), so a lost `done` key
  could land a batch twice; the daily caps would be split or doubled; a unit
  run from a RESHER checkout would judge RESHER with the Lagrange version
  RESHER pins, or need a second Lagrange checkout; and stopping the steward
  would take one pause per repository. What it does better, an
  `ExecCondition` per repository, D4 gets another way.
- **D2. Where a repository's checkout is.** The home repository's root is
  the checkout the command runs from. Any other repository R's root is
  `DIR/R`, DIR being `--checkouts DIR` or else the parent of the home
  checkout; on the host that is `/var/lib/lagrange/steward/resher` beside
  `/var/lib/lagrange/steward/lagrange`. The run checks
  `Repository.name(DIR/R) == R` before the pass; a missing directory or
  another repository's checkout is one escalation in R's digest (the digest
  is keyed by name, which `Repository.name/1` gives from the basename when
  the directory is not a checkout) and no pass. *Rejected:* the loop
  account's own working checkout of R, which is another identity's tree
  (`coding-loop/FR-366`) and which the loop's own git work moves under the
  deploy. *Rejected:* a checkout map in the policy, which is the owner's
  grants as data and names no host paths.
- **D3. Fetch, then stage from the mirror's main.** Each act pass starts
  with `git fetch --quiet origin` in its root, and `HostActions.deploy/2`
  passes `base: "origin/main"` to `Staging.from_verdict/3` when the root has
  an `origin`, else `main` as today. A failed fetch is one result line
  (`fetch:R`) and the pass goes on; staging still refuses a commit it cannot
  find on the base. The shadow fetches nothing, since `coding-loop/FR-497`
  forbids changing the repository and a fetch writes refs; its record names
  the main commit it read instead. *Rejected:* fast-forwarding the
  checkout's `main` each pass, which moves the home checkout's source under
  the running steward and repeats what the converge already does with its
  dirty and ahead checks.
- **D4. Holds: the home hold is the kill switch.** The run reads the hold
  `steward` of the home repository, and a hold of no repository, before its
  first pass; either stops the whole run, as `pause --steward` stops the
  steward today (`coding-loop/FR-367`). The unit's `ExecCondition`
  (`coding-loop/FR-517`) already checks exactly that hold, so the unit stays
  inactive while it is set and needs no change. Each pass of another
  repository reads that repository's hold, as `pass/1` does now, and a hold
  there stops that pass only. *Rejected:* per-repository holds only, with a
  new `--all` for the kill switch. A person who types `pause --steward` in
  the Lagrange checkout, as they do today, would stop Lagrange's pass and see
  RESHER deploys go on, and the unit condition would no longer mean "the
  steward is held".
- **D5. One state, one set of caps.** Act passes read the state file at
  their start and save it after each action, as now, so the run is the
  sequence of its passes. A shadow pass saves nothing, so `run/1` hands each
  shadow pass the in-memory state the previous one returned (a new `pass/1`
  option `:carry`), keeping design D3 of `run-one-steward-pass-in-shadow`
  across repositories. A cap reached in one pass needs no special case: each
  later pass meets it at its first candidate and escalates once in its own
  digest.
- **D6. Holding one repository by name.** `pause|resume --steward --repo
  NAME` calls `Pause` with the name instead of a root (the hold already
  carries only the name). The staging forms need a root, since the staging
  hold and events are keyed by the root's path: `--repo NAME` resolves it as
  `DIR/NAME` from the host profile's `steward: [checkouts: DIR]`
  (`Lagrange.Loop.HostProfile`, the entry `deployment/FR-441` adds), checks
  the name as D2 does, and refuses, changing nothing, when either is
  missing. Enforcement for D1 to D6: the runner and the mix task, graded by
  the scenarios with temp checkouts, bare mirrors and stub deploy scripts.
- **D7. The role.** `lagrange_steward_repos` defaults to the names of the
  loop rows with `staging` (the rows `lagrange_steward_staging_rows` already
  selects), less the home repository. For each, the clone and fast-forward
  tasks of `steward_checkout.yml` run with that row's mirror and
  `lagrange_steward_home/NAME` as checkout; the dependency and compile tasks
  run for the home checkout only, since a deploy command builds in its own
  scratch worktree. A row whose mirror lacks the branch warns and goes on,
  unlike the home checkout of `deployment/FR-441`: the run escalates a
  missing checkout itself, and one product's mirror should not block the
  host's converge. The host profile template writes `checkouts:
  lagrange_steward_home` in the `steward:` entry.

## Edge cases

- **A policy that names only the home repository:** one pass, as today.
- **A repository with an entry and no matching rows:** a pass with no
  candidates; it still records its `steward_pass` event.
- **A dirty checkout of R:** the fetch does not touch the worktree; staging
  deploys from a scratch worktree, so the dirt does not reach a release.
- **The same commit green twice:** `Staging.staged/4` already deploys a
  commit once per root.
- **The home repository held during a shadow run:** the shadow names the
  hold first and decides every repository, as `coding-loop/FR-497` D5 does
  for one.

## Reuse record

- `Lagrange.Loop.Steward.pass/1`: reused per repository, not copied (D1).
- `Lagrange.Loop.Steward.Repository.name/1`: the name check of D2.
- `Lagrange.Loop.Steward.Pause` and `Lagrange.Loop.Steward.Digest`: already
  keyed by name; `Pause` gains a name form (D6).
- `Lagrange.Loop.Staging.from_verdict/3` and its `:base` option; `pause/3`,
  `resume/2` and `log/1` for the `--repo` forms.
- `Lagrange.Loop.HostProfile`: reads the `steward:` entry D6 needs.
- `Lagrange.Loop.Git.run/2`: the fetch.
- `Lagrange.Loop.Test.StewardCase` and `Lagrange.Loop.Test.StewardFake`: the
  fixtures; the fake also reports the root it was called with.
- The `loop_host` role's `steward_checkout.yml` and
  `LagrangeHost.LoopHostCase`: looped per repository and reused by the role
  test.
- Considered and not used: `Lagrange.Loop.Watch`'s per-repository staging
  tick, which judges a watched base, not a verdict row; the loop accounts'
  checkouts (D2).

## Risks / Trade-offs

- [RESHER's deploy script builds a release (`mix deps.get`, `assets.deploy`,
  `release`) as the steward, whose account may lack node, the Hex cache or
  the `insteadOf` rewrite for `ash_sdui`] -> the first deploy that fails sets
  RESHER's staging hold and opens one item with the step and output
  (`coding-loop/FR-046`); task 4.1 reads it. Q2 holds the follow-up.
- [A release build pushes a run past `action_timeout_seconds` (1800) or the
  unit's `TimeoutStartSec` (45 min)] -> a timed-out action fails and is
  retried on a later run (`coding-loop/FR-367`); task 4.1 records the first
  deploy's duration.
- [A Lagrange hold stops RESHER deploys] -> by design (D4); the run's output
  and `status` name the hold.
- [A watched row staged by both its watch and the steward] -> out of scope;
  RESHER's row is `watch: false`.
- [Disk for a second clone and its scratch worktree] -> one clone per staged
  row; task 4.1 records its size.

## Migration Plan

Land after the three changes it depends on. Converge dev1: the role clones
`/var/lib/lagrange/steward/resher` and writes `checkouts:` into the owner's
profile. Run one shadow run as the steward (`mix lagrange.loop steward
--dry-run`) and read RESHER's records; the next timer start acts. Rollback:
revert and converge; the extra checkout is inert and the state file keeps its
shape.

## Open Questions

- **Q1. Where a person holds RESHER's steward pass on dev1.** A
  `pause --steward` typed in a RESHER checkout under the `resher` account
  writes RESHER's own loop database, which the steward does not read.
  Options: (a) `pause --steward --repo resher` from the owner's account
  (D6, this change); (b) the steward also reads holds from each loop
  account's database. Recommendation: (a); (b) crosses the account boundary
  of `coding-loop/FR-366`.
- **Q2. The steward's toolchain for a product release build.** Options:
  (a) the role gives the steward account the loop accounts' language
  toolchain and the `insteadOf` include; (b) the product's deploy command
  builds in a container. Recommendation: (a), in a follow-up drafted from
  the failure task 4.1 records, if any; this change does not guess the step.

## Forward review

### Related changes

- `stage-a-main-whose-host-prepush-row-is-green`: makes the deploy accept a
  host `green` row; without it every RESHER deploy this change reaches ends
  "the row is not a green prepush row of a commit". Dependency.
- `run-one-steward-pass-in-shadow`: the shadow mode D1 and D5 extend per
  repository. Dependency.
- `fix-three-loop-host-silences-found-on-1119`: `deployment/FR-441` (the
  checkout task and the profile's `steward:` entry D6 and D7 extend) and
  `coding-loop/FR-591` (the `steward_pass` event each pass records).
  Dependency.
- `steward-the-loop-host-by-a-written-policy`: owns the pass, policy and
  actions; not edited.
- `prove-and-stage-a-products-main-on-the-platform`: owns
  `coding-loop/FR-361`, the deploy each RESHER pass calls; not changed.

### Options

Two-way door: `run/1` around `pass/1`, a role loop and three flags. Revert
returns to one pass for the home repository.

### Load and time budget

Per run, one `git fetch` per repository from a local bare mirror (under a
second for a clean fetch) and one pass per repository, each of the size a
pass has today. A deploy's build time is the product's and is measured by
task 4.1, not assumed.

### Complexity

Linear in the policy's repositories times their rows, as one pass is in its
rows.

### Resource bounds

One clone and one scratch worktree per staged repository in the steward's
home. No new process, timer or database.

### Recursion and re-entry

None. The unit is `oneshot`, so systemd starts no second run while one runs;
`Staging.from_verdict/3` keeps its lock per root.

### Failure and degraded mode

A missing checkout escalates and skips one repository; a failed fetch goes
on with what the checkout has; a failed deploy holds only its repository's
staging. The home repository's pass runs whatever happens to the others.

### Security and tenancy

The steward keeps its one account, key-less, with the loop database of one
account and `sudo lagrange-serve` for staging rows only (`coding-loop/FR-366`).
The new checkouts are clones of local mirrors; no production host or key is
added.

### Public interface

`Lagrange.Loop.Steward.run/1` (internal tier), the `pass/1` option `:carry`,
`mix lagrange.loop steward --checkouts DIR`, the `--repo NAME` forms of
`pause`, `resume` and `log`, and the host profile key `steward: [checkouts:]`.

### Observability

Each record and result line names its repository; each pass records its own
`steward_pass` event; the action log rows already carry the repository.

### Second and third step

Q2's toolchain; then the same run serves Axonn or any product whose loop row
sets `staging` and whose repository the policy names, with no code change.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/steward.ex:54-124`,
`packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex:42-52`,
`packages/lagrange_loop/lib/lagrange/loop/staging.ex:117-161` and `:441-445`,
`packages/lagrange_loop/lib/lagrange/loop/steward/pause.ex:45-64`,
`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/steward_checkout.yml`,
`packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-steward.service.j2`,
`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:236-256`.
