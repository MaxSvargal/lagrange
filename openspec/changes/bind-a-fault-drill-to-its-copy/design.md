## Decisions

- D1: the drill's repo is `Lagrange.Loop.DrillRepo`, started on `profile.database`, and passed to every Ash call as `context: %{data_layer: %{repo: repo}}`. Alternative, a dynamic repo in the process dictionary: rejected, a call without it would silently use the default repo.
- D2: the repo is asked `select current_database()` and must name the profile's database; this refuses a repo that was handed in or configured to another one.
- D3: the OS user is `id -un`, compared with `profile.user`.
- D4: the poll reads alerts that are open or closed after the injection, and dates a detection at the later of the alert's insertion and the injection.

## Forward review

### Related changes

- `archive-the-wal-before-the-drill-restores`, `let-a-product-set-its-backup-retention-and-drill`, `cover-every-guest-in-the-host-backup-and-drill`: backup restore drills, a different drill; none applies.
- Builds on the loop's own Postgres (`coding-loop/FR-758`) and the drill profile of `coding-loop/FR-2038`.

### Options

Two-way door: the drill's repo and two guards are local to `Lagrange.Loop.Drill`; removing them changes no stored data or interface.

### Load and time budget

One repo start, one `select current_database()` and one `id -un` per drill run, under 1 s beside the drill's own poll.

### Complexity

O(f) in the faults of one drill, eight kinds today.

### Resource bounds

One repo process with its pool for the drill's life, stopped when the drill ends; a crash leaves the copy's rows, which the copy owns.

### Recursion and re-entry

A drill does not start a drill; a second run against the same copy finds the alerts the first left open and counts them as detected at its own injection (D4).

### Failure and degraded mode

A wrong user or database refuses the drill before any write and names what matched; the live loop keeps running untouched.

### Security and tenancy

The guards are the point: no drill write reaches a live loop's database or host user (D2, D3).

### Public interface

None new for a consumer: `mix lagrange.loop drill` keeps its arguments and gains two refusals.

### Observability

The metric: drill faults landing in a live loop's database or host stay 0; each refusal prints the matched user or database.

### Second and third step

Run the drill on each copy from the watch tick; at 10x fault kinds the per-fault poll stays bounded by the copy.
