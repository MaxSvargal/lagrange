## Why

The owner granted automatic RESHER staging deploys, and the dev server's
policy `/etc/lagrange/steward.exs` holds the entry `deploy-resher-staging`
for repository `resher`. It has never fired. The steward's unit runs one pass
from its own checkout, `/var/lib/lagrange/steward/lagrange`
(`packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-steward.service.j2`),
and the pass keeps only the stream rows of that checkout's repository
(`triggers/2`, `packages/lagrange_loop/lib/lagrange/loop/steward.ex:123-124`;
`repo:` defaults to the root's name, `steward.ex:110`). So every RESHER row is
dropped before any policy entry is matched. MEASURED 2026-11-20 on dev1 (read
only, `docs/agents/measurements.md` of lane `lane/speed-hybrid-1120`, section
"From the steward's deploy actions on dev1"): 96 action-log rows from
2026-11-19T19:47Z to 2026-11-20T10:04Z, all `answer` actions of `lagrange`;
4 green RESHER `prepush` rows in that window; 0 deploys.

Keeping the rows of other repositories is not enough on its own. Every check
of a pass takes the root of one repository: the hold and the digest
(`coding-loop/FR-516`), the deny list and the author check, and the staging
deploy, which reads the repository's own `.gatehouse.exs`, runs its own
command in a worktree of that repository (`coding-loop/FR-309`) and keeps its
hold and its `refs/deploy/staging` there (`coding-loop/FR-046`). The steward
has no checkout of RESHER on the host.

## What Changes

- **One run passes every repository its policy names (`coding-loop/FR-620`).**
  `mix lagrange.loop steward` runs the existing pass once per repository the
  policy names, in the order the policy first names them, each in the
  steward's checkout of that repository: its own checkout for its own
  repository, else the directory of that name beside it. Each act pass first
  fetches its checkout from its mirror and stages from the mirror's main. A
  repository with no checkout, or a checkout of another repository, gets one
  escalation in its own digest and no action. The daily caps and the state
  file stay one for the whole run.
- **Holds per repository, kill switch kept (`coding-loop/FR-621`).** The hold
  `steward` of the repository the steward runs from still stops the whole
  run, as `pause --steward` does today (`coding-loop/FR-367`,
  `coding-loop/FR-517`). The hold of any other repository stops only that
  repository's pass. The staging hold, rollback, deploy ref and digest stay
  per repository.
- **A person holds one repository from the steward's host (`coding-loop/FR-622`).**
  `pause|resume --steward --repo NAME` and `pause|resume|log --staging --repo
  NAME` act on repository NAME from any checkout that shares the steward's
  loop database. The staging forms find the steward's checkout of NAME
  through the host profile's `steward: [checkouts: DIR]`.
- **The shadow pass covers every repository (`coding-loop/FR-623`).**
  `--dry-run` records each repository's decisions and fetches nothing.
- **The host gives the steward a checkout per staged repository
  (`coding-loop/FR-624`).** The `loop_host` role clones each loop row with
  `staging` from its mirror beside the steward's own checkout, keeps it on
  its branch, compiles none of them, and writes the checkouts' directory into
  the `steward:` entry of the host profile.

## Non-Goals

- Changing the policy file's format. An entry already names its repository.
- A unit, timer or process per repository; design.md says why.
- Staging a watched row from the steward. RESHER's row is `watch: false`
  (`coding-loop/FR-361`); a watched row keeps its watch's own staging.
- Reading holds from other loop accounts' databases. The steward reads and
  writes the one database of the account it serves (`coding-loop/FR-366`).
- The status word of a green host row: `stage-a-main-whose-host-prepush-row-is-green`
  changes that, and this change depends on it.
- Production. The steward never deploys there.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `loop-watch`: `coding-loop/FR-620` to `coding-loop/FR-624` (added), beside
  the steward's `coding-loop/FR-516` and `coding-loop/FR-517`.

## Metric

- RESHER steward `deploy` actions on dev1 per green RESHER main `prepush`
  row newer than the staged commit. Base: 0 of 4 on 2026-11-20 (Why). Target:
  one deploy action for each such row's commit, counted from the steward's
  action log a day after landing and converge (task 4.1).

## Impact

- `lagrange_loop`: `Lagrange.Loop.Steward` (a run over repositories around
  `pass/1`), `Lagrange.Loop.Steward.HostActions` (the deploy's base),
  `Lagrange.Loop.Steward.Pause`, `Lagrange.Loop.Staging` (the forms with a
  named repository), `Lagrange.Loop.HostProfile` (`steward: [checkouts:]`),
  `mix lagrange.loop` (`steward`, `pause`, `resume`, `log`).
- `lagrange_host`: the `loop_host` role's `steward_checkout.yml`, its
  defaults and the host profile template.
- Depends on `stage-a-main-whose-host-prepush-row-is-green` (a host `green`
  row stages), `run-one-steward-pass-in-shadow` (the shadow mode this extends)
  and `fix-three-loop-host-silences-found-on-1119` (the checkout task and the
  profile's `steward:` entry this extends, and the `steward_pass` event each
  pass records).
