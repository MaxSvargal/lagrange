## Context

The gate asks a machine questions and treats the answers as properties of
the code. On 2026-11-07 the answers differed by machine: a Mac with
Homebrew PostgreSQL on 5432, a Garage on 9002, migrated databases and
hand-installed tools passed what a clean Ubuntu host failed. The fix is not
to make the server look like the Mac. It is to make the machine stop being an
input, and to name one machine whose answer is the record.

Related changes, and what each leaves to this one:

- `converge-a-loop-host-in-one-command` (`lane/loop-host`) provisions the
  loop host, probes it (`deployment/FR-251`) and adds `tools:` to a step
  (`testing/FR-1106`). Its D5a exports `LAGRANGE_TEST_DATABASE_URL` for the
  suites; D4 below drops that and reuses D5a's `sshd` `SetEnv` and
  `environment.d` mechanism for `GATEHOUSE_REFERENCE`. Task 5.1 reconciles.
- `block-the-next-landing-on-a-red-full-run` (`gates/FR-010`, `FR-011`) owns
  the post-push run and the block. D4 and D5 add a stamp and a trigger.
- `check-docker-before-the-docker-tier` owns the Docker probe; the doctor
  calls it.
- `keep-lanes-from-filling-the-disk` owns the free-disk floor and the
  `environment` outcome (`testing/FR-1059`); the doctor reads the floor.
- `route-each-task-to-the-platforms-command` (`lane/task-routing`,
  `verification/FR-1157`) makes a new source rule run on the whole tree.
- `report-every-failure-in-one-run` and `turn-each-fixed-failure-into-a-guard`
  (same series) own keep-going, the failure report and the guard habit.

### Measurements

None. No duration or round-count claim is made beyond the reported rounds in
the proposal. Task 6.1 records the first reference run's duration and the
cost of the fresh template as `MEASURED` rows in
`docs/agents/measurements.md`.

### Reuse record

| Need | Existing piece | What this change adds |
|---|---|---|
| Own database and object store on free ports | `LagrangeTestKit.Database.open/3`, `ObjectStore.env/1`, `ServicePin` (pinned images in `services.env`) | `LagrangeTestKit.Hermetic`: the host-variable list, the ignore-and-print step, the no-probe and no-reuse behavior |
| Named-server escape | `Database.open/3` (`DATABASE_URL`, `LAGRANGE_DB_HOST`), `testing/FR-063` | nothing; it stays for a bare run |
| A source rule over test setup | `Gatehouse.SourceRules.*` and the `source_rules:` block of `.gatehouse.exs` | `AmbientServices` beside them |
| Whole-tree run of a new rule | `verification/FR-1157` | nothing |
| A missing executable ends `environment` | `testing/FR-1106` (`tools:`), `testing/FR-1059` | the doctor lists all problems at once and adds version, group and port checks |
| Docker answers | `check-docker-before-the-docker-tier` | the group diagnosis |
| Free disk | `keep-lanes-from-filling-the-disk` floor probe | called, not copied |
| Heavy-run lock port | `Gatehouse.HeavyRun` (`GATEHOUSE_HEAVY_PORT`) | a free-port check on it |
| Full run, note, push of the ref | `Ops.FullRun`, `mix lagrange.full_run`, `gates/FR-010` | `reference` and `advisory` stamps, a fresh clone, the nightly trigger |
| Exporting a variable to a loop account | D5a of the converge change | `GATEHOUSE_REFERENCE` as one more variable |

Candidates looked at and not taken: a devcontainer or Nix shell for the
whole toolchain (a second source of versions beside `mise.toml`, and a
rewrite of how every account runs commands); making the hermetic kit the
default for a bare `mix test` (it would change `testing/FR-019` and
`testing/FR-063` and take the no-Docker escape from a developer);
`mise doctor` (checks mise, not the gate's ports, group or services).

## Decisions

### D1. `GATEHOUSE_HERMETIC=1` scopes the behavior, and one list names the variables

The kit changes behavior on the variable, not on being in a container or on a
server. Every lane the gate starts sets it (the lane and repeat environments in
`Gatehouse.Tests`), so `mix precommit`, `mix prepush` and the full run share
it, and `mix test` typed by hand does not. One list,
`LagrangeTestKit.Hermetic.ambient_names/0`, holds the variables of
`testing/FR-1107`. The kit applies it to its own reads at the top of
`Database.open/3`, `ObjectStore.env/1` and `Bucket.connection/2`, and
`Gatehouse` applies it to the lane environment, so that a test which reads
`System.get_env("DATABASE_URL")` itself sees it unset. The kit's own
variables for the processes it starts (`mix_build/3`) are set after the
filter and are not on the list in that role.

Alternatives: stripping only in the lane environment (misses the `9002`
probe, which is not a variable); only in the kit (misses a test that reads the
variable). Both read one list, so they cannot drift.

### D2. A template is built per run, shared by the run's lanes

Today the kit keys a template by the migrations' content hash and reuses it
(`template_name`). Under the hermetic variable the template name also carries
the run id, so an earlier run's template is never found, and the lanes of one
run share one. A migration therefore compiles and runs once per gate run.
Cost: the migrations' time per run, stated in the proposal's task 6.1 as a
measurement to take, not a claim. Alternative: drop the template for a fresh
`CREATE DATABASE` per lane; rejected, it multiplies the cost by the lane count.

### D3. The rule reads setup files and tells the author what to write instead

`AmbientServices` matches three shapes in `config/*.exs` of a package under
`config_env() == :test`, in `test/test_helper.exs` and in `test/support/**`:
a quoted `localhost`, `127.0.0.1` or `[::1]` followed by `:` and digits; a
`scheme://user:password@`; and `System.get_env`/`fetch_env!` of a name on the
list of D1 or matching `*_URL`, `*_HOST`, `*_PORT`, `*_TOKEN`, `*_SECRET`.
The fix it names is the kit: a package's test config drops its `url:` and
keeps `pool`, `pool_size` and `log`, and `LagrangeTestKit.start/1` sets the
repo's url from the run's database. Task 2.1 first checks that `start/1`
does set it for a repo whose config has no url; if it does not, that is
the first thing the task fixes. A reasoned `# ambient-ok:` line is the
permit, so a legitimate fixture is an author's decision on a line a
reviewer reads.

### D4. The reference marker is a variable, set where the host sets the others

`GATEHOUSE_REFERENCE=1` is exported to every account of a loop host by the
mechanism D5a of the converge change defines (`sshd` `SetEnv` for
non-interactive commands, `environment.d` for the user manager), and by the
loop runner from `reference: true` in the host profile, so that a unit started
with no session still has it. The stamp is one field in the note that
`gates/FR-010` writes, so a reader that ignores it still reads a valid note.
The unstamped-note rule keeps every note written before this change valid.
Alternative: decide by hostname or by `GATEHOUSE_LOOP`; rejected, a second loop
host or a test fixture would then be "the reference" without saying so.

### D5. A reference run clones; the nightly run is a trigger, not a scheduler

`Ops.FullRun` today builds an environment from an allowlist and runs in a
detached worktree. The reference run keeps the allowlist and replaces the
worktree with `git clone --no-hardlinks` of the local mirror into an empty
directory under the run's temp root, removed at the end, so no `_build`, `deps`
or database is shared with an earlier run. The nightly run is one more
condition in the loop that already polls for a new head after a push: no
`reference` note dated today (UTC) and a head newer than the last one. The
state is the notes, so a restart cannot start two runs, and the run lock of
`gates/FR-010` keeps a long run from being doubled. No timer file, no cron.

### D6. The doctor is a list of checks, each returning zero or more problems

`Gatehouse.Doctor.checks/0` returns `{name, fun}` pairs; each `fun` returns a
list of `%{what, install}` problems; the task prints all of them and exits 75
if any. The gate's first step on a reference or loop machine is `doctor`, so
`environment` ends the run before a lane starts. A problem's `install` text
is data in the check, not a computed command, so a person reads what they will
run; the `docker` group line is printed and never run.

## Enforcement mechanism

- Behavior: `testing/FR-1107` is enforced at runtime by the kit (it ignores and
  prints) and checked by its tests; a gate lane that lost the variable is
  caught by a lane-environment test.
- Code: `gates/FR-015` is a source rule in `precommit`, on the whole tree the
  first time (`verification/FR-1157`).
- Machine: `gates/FR-016` is a gate step on a reference or loop machine; a
  problem is an `environment` end, not a code failure.
- Record: `gates/FR-017` and `FR-018` are read by `gates/FR-011`'s block, so a
  Mac note cannot clear a red head.

## Risks / Trade-offs

- A fresh template per run costs the migrations' time on every gate run,
  including a Mac. The run shares it across its lanes; task 6.1 measures it.
- A reference machine that is down means no `reference` note and no clear of a
  red head; `gates/FR-011` already says an unreadable note does not block, and a
  person can clear (`mix gatehouse.main_red clear`).
- A broad `*_URL` match flags a legitimate fixture; the reasoned permit is the
  release valve, and the rule reads setup files only.
- The doctor's version check depends on `mise.toml` being the single source;
  a tool pinned elsewhere is not checked.
