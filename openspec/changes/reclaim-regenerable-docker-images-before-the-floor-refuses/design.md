## Context

The floor check reads the Docker VM's free disk with `df` in a throwaway
container and raises below the floor
(`packages/gatehouse/lib/gatehouse/heavy_run/docker_disk.ex:20-26`, `:44-50`,
`:69-80`). It is the only thing between a full VM and a run that would fail
half way with `no space left on device`
(`openspec/changes/keep-lanes-from-filling-the-disk`, `testing/FR-1057`), so
it must stay. Its cost is that a refusal makes a person clean by hand what
the seat could clean itself. The draft `heal-gate-environment` adds the safe
tier of that clean-up (`testing/FR-1377`: stopped containers, build cache,
dangling images) and leaves tagged images alone. This change adds the next
tier, the one the 2026-11-23 measurement needed.

## Evidence

MEASURED 2026-11-23 on the workstation seat (macOS, Docker Desktop VM of
39.1 GB), as given in the brief that asked for this draft; its command output
is not on the host that wrote this change (130.17.17.61):
- RESHER `mix prepush` failed after all its checks passed: `heavy run: the
  Docker VM has 2.4 GB free, below the 3 GB floor` (prepush exit 1). The
  shortfall is 0.6 GB.
- `docker system df`: images 17.33 GB with 11.3 GB reclaimable; dangling
  images 0 B; build cache 4.08 GB with 207 MB reclaimable.
- The images were mostly per-tree tags of another repository on the seat,
  `axonn-sandbox-fullstack:<tree>`, 1.93 to 1.98 GB each, several trees kept,
  one 4 days old with only exited containers, and superseded untagged base
  images that running containers still held.
- After removing one untagged image and the other repository's churn, the
  free space was 6.0 GB.

Reading from that: the first two tiers of `testing/FR-1377` could free at
most 207 MB of cache and the stopped containers' layers (their size was not
reported) against 0.6 GB, so one 1.95 GB per-tree image is what closes the
gap. The untagged base images held by running containers cannot be removed
without stopping the containers; they are named, not removed (D6).

MEASURED 2026-11-23, read on `origin/main` (`c75688f9c`) of this repository:
- the floor check and its refusal: `docker_disk.ex:20-26`, `:44-50`; called
  from `heavy_run.ex:49`, `:74`, `:80` and `lagrange@a7591eb54:packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:1033`;
- the probe's bound, 30 s: `docker_disk.ex:16`, `:61-67`;
- no code removes an image: `git grep` for `image rm`, `image prune`, `system
  prune` and `builder prune` over `packages` finds `lagrange-scratch:66-70`
  (a Linux loop host's daily pass, `--filter until=48h`) and
  `lagrange_browser/image_prune.ex:12-26` (the other tags of one repository,
  after a build), and nothing in `packages/gatehouse`.

## Goals / Non-Goals

Goals: below the floor the seat frees what a build regenerates, names what it
did, and refuses with the facts when that is not enough. Non-goals: the
tiers of `testing/FR-1377`, volumes, untagged images, the loop host's disk
(see the proposal).

## Decisions

### D1. A second tier inside `check!/1`, after the first (`testing/FR-1531`)

`check!/1` today reads the free disk and raises below the floor. The order
becomes: read; below the floor, the pass of `testing/FR-1377` and a new read;
still below, the image tier of this change; a read after each removal; raise
only when the last read is still under the floor. A new module
`Gatehouse.HeavyRun.DockerReclaim` holds the selection and the removal, so
`docker_disk.ex` keeps its probe and its message. The tier runs wherever the
check does: a hold, a turn, and the queue's admission. Several turns of one
run may enter at once; a second `docker image rm` of an image already gone
fails and counts as kept, so no lock is needed.

### D2. What qualifies, and why each rule (`testing/FR-1531`)

- *The tag is a full git object id.* It is the one thing that says "per tree"
  without knowing the other repository. Moving or named tags (`latest`,
  `3.20.10`, `16`) are never touched. The brief names the tag `<tree>`; its
  length on the seat is read once in task 3.1 before the rule is final.
- *No container uses it.* The check lists containers with their image id; and
  `docker image rm` without `--force` refuses an image any container holds, so
  the rule holds twice. The exited containers of the 4-day-old image in the
  measurement are removed by the container prune of `testing/FR-1377`, which
  runs first; this is why the change depends on it.
- *Older than `min_age_h`, not among the newest `keep` of its repository.*
  A run that started a build a minute ago, or that is about to run the
  newest image of a repository we know nothing about, is never cut under.
  Defaults 24 h and 2 keep the current tree and the one before it.
- *Not the HEAD commit or tree of a worktree of a known checkout.* The known
  checkouts are the running run's repository and `roots`. Per root, `git
  worktree list --porcelain` gives each worktree's HEAD, and `git rev-parse
  HEAD^{tree}` its tree. An image of a tree that is a worktree's HEAD is the
  image its next run needs, however old.

Alternative: remove every unused image older than a bound, as `lagrange-scratch`
does on a loop host (rejected: it removes base images a lane is about to use,
the reason `testing/FR-1377` spares tagged images). Alternative: remove by
size, largest first (rejected: the largest image is the one a build takes
longest to regenerate).

### D3. Oldest first, one at a time, stop at twice the floor (`testing/FR-1531`)

Oldest first removes what is least likely to be wanted. The free disk is read
again after each removal because layers shared between trees make an image's
listed size an overstatement: in the measurement every tree is 1.93 to 1.98 GB
and they share a base. Stopping at the floor would leave the next run refused
at once, since a run builds one image of about 2 GB (the measured size), so
the target is twice the floor, 6 GB at the default, which is also the free
space the measurement reached by hand. `max` bounds the pass: 6 images at the
measured size is about 12 GB, more than the whole reclaimable total there.

### D4. `roots` names the other repositories' checkouts (`testing/FR-1531`)

The seat knows its own run's repository. The other repository's checkouts
come from `roots`, a list the person writes once in `.gatehouse.exs` (an
absolute path each; a path that is not a git checkout is named in the reclaim
line and skipped). Without `roots` the age and `keep` rules still stand, so
an unlisted repository loses only trees that are old and not its newest two.
Alternative: read the roots of the seat's recent queue tickets
(`"root"`, `packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:231`, kept 7
days), which needs no setting where runs go through the queue (not decided:
the workstation's `mix prepush` holds its seat directly, so its other
repository may leave no ticket; second step).

### D5. Record and say it (`testing/FR-1503`)

One TSV row per removal in `gatehouse/docker-reclaim.tsv`, beside
`seat-history.tsv` (`Gatehouse.HeavyRun.Seat.history_path/0`,
`packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:191-193`), so a person who
asks "what ate my image" has the tag, the listed size and the free disk on
both sides. The file is append-only text of one short row per removal, and no
removal happens above the floor, so it grows only when the seat was short.

### D6. The refusal names the five largest holders (`testing/FR-1503`)

The message of `testing/FR-945/S1` stays whole, so a script that reads it
keeps working. Five lines follow, each with the size, the age in days and why
it was kept. That includes the superseded untagged base images that running
containers hold: they are listed with the container's name, since only the
person can stop them.

## Risks / Trade-offs

- An image the other repository's next run needs may be removed and rebuilt,
  about 2 GB of build. The cost of that rebuild was not measured. The age,
  `keep` and HEAD rules are there to make it rare, and the off switches stay.
- `docker image rm` of a tag that shares layers frees less than its size; D3
  reads again each time, so the pass does not overcount.
- A tag of another tool that happens to be a 40-hex id would qualify. Such a
  tag is also regenerable in the only case measured; the rule `keep` and the
  age still apply.

## Forward review

### Related changes
- Draft `heal-gate-environment` (`testing/FR-1377`, `docker_reclaim`): the
  first tier; this change depends on it and is off with it.
- In-progress `protect-the-dev-machine` (`testing/FR-945`): the floor.
- Approved `declare-gatehouse-settings-in-one-schema` (`gates/FR-041`): the
  section of the setting moves from `heavy_run` to `heavy` once built.
- Approved `automate-the-orchestrators-routine-found-on-1123`
  (`coding-loop/FR-767`, branch `draft/automate-routine-1123`): a free-space
  watermark for the loop host's file system; this one is for the Docker VM and
  runs at the heavy-run check, not before a loop start.
- Approved `keep-a-hosts-workspace-under-a-ceiling` (`deployment/FR-357`):
  the daily image prune of a Linux loop host.
- Approved `keep-lanes-from-filling-the-disk` (`testing/FR-1057`,
  `testing/FR-1061`): the host volume's floor and the orchestrator's clean-up.

### Options
Reclaim tagged per-tree images by rule (chosen); only the tiers of
`testing/FR-1377` (rejected, the measurement); ask the person and wait
(today); a time-based prune of all unused images (rejected, D2).

### Load and time budget
One `docker image ls` and one `docker ps -a` per pass, one removal and one
probe per image, at most `max` of them, each probe bounded by 30 s. Nothing
runs when the disk is at or over the floor.

### Complexity
One new module of about 120 lines, a few lines in `check!/1`.

### Resource bounds
`max` removals per pass, twice the floor as the stop, one row per removal.

### Recursion and re-entry
The pass starts `docker` and `git`, never a heavy run, so the check does not
call itself.

### Failure and degraded mode
Docker unreachable: skip, as today. A listing or removal that fails is named
in the reclaim line and the run goes on to the refusal with what it has.
`git` failing in a root leaves that root's trees unprotected by HEAD, so the
pass skips the whole tier and names the root.

### Security and tenancy
The pass acts only on the Docker daemon the probe already uses and on paths
the person's `.gatehouse.exs` names.

### Public interface
One setting `docker_reclaim_images:` (keyword or `false`), one printed line,
one file, five more lines in a refusal.

### Observability
The reclaim line, `docker-reclaim.tsv`, and the holders in the refusal.

### Second and third step
Read the roots from the queue tickets (D4); keep only images whose repository
the seat has ever run.
