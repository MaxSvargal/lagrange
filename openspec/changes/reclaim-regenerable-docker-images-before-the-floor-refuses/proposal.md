## Why

A heavy run refuses to start when the Docker VM's free disk is under the
floor, 3 GB by default (`packages/gatehouse/lib/gatehouse/heavy_run/docker_disk.ex:20-26`,
`:44-50`, `testing/FR-945`). The check runs when a run takes its seat
(`packages/gatehouse/lib/gatehouse/heavy_run.ex:49`), before each turn
(`packages/gatehouse/lib/gatehouse/heavy_run.ex:74`, `:80`) and when the queue
admits a run (`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:1015`). Its
message names the free space, the floor and `docker system df`, and stops. It
never reclaims anything, so a person reads `docker system df` and cleans by
hand.

On 2026-11-23 on the workstation seat (macOS, Docker Desktop VM of 39.1 GB)
RESHER's `mix prepush` passed every check and then failed with `heavy run: the
Docker VM has 2.4 GB free, below the 3 GB floor`. The shortfall was 0.6 GB.
`docker system df` showed 17.33 GB of images with 11.3 GB reclaimable,
dangling images 0 B, and a build cache of 4.08 GB with 207 MB reclaimable. The
11.3 GB was tagged images, mostly per-tree images of another repository on the
same seat (`axonn-sandbox-fullstack:<tree>`, 1.93 to 1.98 GB each, several
trees kept, one 4 days old with only exited containers), plus superseded
untagged base images that running containers still held. Removing one untagged
image and the other repository's churn brought the free space to 6.0 GB.

The draft `heal-gate-environment` (`testing/FR-1377`) already reclaims before
the refusal, but only what no tag names: stopped containers, build cache and
dangling images, and it says tagged images are never removed. On this
measurement that tier frees at most 207 MB of cache plus the stopped
containers' layers, against a 0.6 GB shortfall, so the run would have refused
all the same. What stood in the way is a tagged image of a tree that no
worktree is on any more, and that is regenerable by a build.

## What Changes

- **`testing/FR-1531`: below the floor, after the reclaim of `testing/FR-1377`,
  the seat removes per-tree images it can regenerate.** An image qualifies
  when its tag is a full git object id, no container uses it, it is older than
  `min_age_h` (default 24), it is not among the newest `keep` (default 2) of
  its image repository, and its tag is not the HEAD commit or tree of any
  worktree of the running run's repository or of the `roots` the setting
  names, which are the other repositories' checkouts on the seat. It removes
  them oldest first, without `--force`, reading the free disk again after each,
  and stops at twice the floor, after `max` images (default 6), or when none
  qualifies. It never removes a volume, an untagged image, or a tag that is not
  a git id. `heavy_run: [docker_reclaim_images: false]` keeps today's refusal
  for this tier.
- **`testing/FR-1503`: the pass records what it freed, and the refusal names
  the largest holders.** Each removal appends a row to `docker-reclaim.tsv`
  beside the seat history and the run prints one `heavy run:` line with the
  free disk before and after. When the disk is still under the floor, the
  refusal of `testing/FR-945` keeps its text and adds the five largest images
  with their size, age and the reason each was kept.

## Non-Goals

- The reclaim of stopped containers, build cache and dangling images, and its
  `docker_reclaim: false` switch: draft `heal-gate-environment`
  (`testing/FR-1377`). This change runs after that pass and is off with it.
- Volumes, untagged images, and growing the Docker VM disk.
- The floor's default and the refusal itself (`testing/FR-945`): both stay.
- The loop host's disk: approved
  `automate-the-orchestrators-routine-found-on-1123` (`coding-loop/FR-767`,
  branch `draft/automate-routine-1123`) frees worktrees and `_build` below a
  share of the loop host's file system, not the Docker VM. The daily scratch
  pass of approved `keep-a-hosts-workspace-under-a-ceiling` (`deployment/FR-357`,
  `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-scratch:66-70`)
  prunes images older than 2 days with `docker image prune --all` on a Linux
  loop host's account once a day, as the systemd timer `lagrange-scratch@ACCOUNT.service`
  of the `loop_host` role (its header), which a macOS workstation does not run;
  and once a day does not help a run that refuses now. The orchestrator's `mix
  gatehouse.disk` and the up-front volume floor of `testing/FR-1057` read the
  host volume, not Docker's.
- Why another repository keeps several trees. `LagrangeBrowser.ImagePrune.superseded/2`
  removes the other tags of a repository after a build
  (`packages/lagrange_browser/lib/lagrange_browser/image_prune.ex:12-26`); whether that
  repository's build calls it is that repository's change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1531` and `testing/FR-1503` (added). They extend
  `testing/FR-945` and `testing/FR-1377` without modifying them.

## Impact

- `packages/gatehouse/lib/gatehouse/heavy_run/docker_disk.ex` (`check!/1`
  calls the new pass between the probe and the refusal, and the refusal text).
- `packages/gatehouse/lib/gatehouse/heavy_run/docker_reclaim.ex` (new): the
  selection, the removal and the record.
- `packages/gatehouse/test/gatehouse/docker_reclaim_images_test.exs` and
  `packages/gatehouse/test/gatehouse/docker_reclaim_record_test.exs` (new).
- `packages/gatehouse/CHANGELOG.md`, `packages/gatehouse/usage-rules.md`: the
  setting.
- The setting sits in the section that holds `docker_free_floor`: `heavy_run:`
  today (`docker_disk.ex:38-42`), `heavy:` once approved
  `declare-gatehouse-settings-in-one-schema` (`gates/FR-041`) is built.

## Consumers

- RESHER's workstation seat (the measured case) and Axonn, whose `.gatehouse.exs`
  runs `mix prepush` under the heavy-run floor on the owner's Mac (as the
  Consumers of `heal-gate-environment` say). Cost: a
  `roots` list naming the other repository's checkout, once. Escape hatch:
  `heavy_run: [docker_reclaim_images: false]`, or `docker_reclaim: false`.
- Reelsberry, which runs the same heavy run. Cost: none. Same escape hatch.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Heavy runs refused on the Docker floor with regenerable tagged images on the seat | 1 on 2026-11-23 (MEASURED, brief) | 0 |
| Hand removals of images to start a prepush | 1 on 2026-11-23 | 0 |
| Docker free disk after a reclaim | 2.4 GB before, 6.0 GB after by hand | at least twice the floor, or named holders |
