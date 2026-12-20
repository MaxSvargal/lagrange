## MODIFIED Requirements

### Requirement: `deployment/FR-1676` - the loop_host role makes `lagrange-mix` the mix of a loop host with a check host

With `lagrange_loop_check_hosts` set, the loop_host role SHALL install
`lagrange-mix` and link it as `mix` first on every PATH of the host:
`/usr/local/sbin/mix` (before the toolchain's `/usr/local/bin` in sudo's
`secure_path`, in systemd's and in the login PATH) and `~/.local/bin/mix`
of each loop account (before mise's shims). Its settings SHALL name the
check hosts, space-separated with the primary first, the first row's
check-host key, the toolchain's mix, the CPU ceiling
(`lagrange_loop_mix_cpu_ceil_pct`, 80), the fallback slots
(`lagrange_loop_mix_local_slots`, empty for the cores divided by 4) and
their directory (`lagrange_loop_mix_slot_dir`, `/run/lagrange-mix`, which
the role creates for every account by a tmpfiles rule).
`lagrange-mix` SHALL send the work tree as one git bundle over its merge
base with main (HEAD, the index as a commit, the work tree as a commit,
never `_build` or `deps`) with the command's directory, arguments, Mix and
Gatehouse environment and git identity, to `lagrange-lane-gate REPO
mix:SPEC` on the primary. It SHALL stream the output, exit with the
command's status, apply only the files the command changed, set the index
it left and, when it committed, move HEAD to its commit. A refusal for
busy seats, and ssh's 255 before a seat took the run, SHALL make it place
the run as `coding-loop/FR-1919` sets: on a further check host with
`--fallback`, else the toolchain's mix here under `nice -n 19` in an idle
scope while this host has room and a fallback slot, with
`build:fallback:HOST` on stderr and a line in
`$XDG_STATE_HOME/lagrange/build-fallback.log`, and otherwise wait, say so
once and ask again. `mix lagrange.loop` SHALL
run the toolchain's mix here on the seat's build of the same tree and env,
cached by tree. Every run it starts here, a fallback or the loop's VM, SHALL carry
`GATEHOUSE_LOCAL_ONLY=1`, so this shim alone places a check: no route of
Gatehouse or the loop asks a seat a second time, and each mix such a run
starts comes back through the shim. A command with an argument `-` SHALL get this stdin on the seat
as the file `.lagrange-mix-stdin` of the sent tree, which never comes back.
An agent hook's task, `mix gatehouse.openspec.protected_paths` (the
plugin's PreToolUse hook) and `mix gatehouse.githooks` (its SessionStart
hook), SHALL never be sent to a seat or wait for one: it SHALL run here
like the loop's VM, on the cached build of the same tree, else on the
newest cached build of the repository; with no cached build it SHALL run
the toolchain's mix here at nice 19 without saying `build:fallback:130`.

#### Scenario: a command that commits moves HEAD here {#deployment/FR-1676/S1}
- **GIVEN** a work tree on the loop host
- **WHEN** a mix command commits on the seat
- **THEN** HEAD here is that commit, over the HEAD it had, with this account's git identity, and the tree is clean

#### Scenario: a check host that does not answer counts as busy {#deployment/FR-1676/S2}
- **GIVEN** an ssh that exits 255 once and a loop host at its CPU ceiling
- **WHEN** a mix command runs
- **THEN** the shim says once that it waits, asks again, and the command runs on the seat, never here and with no fallback

#### Scenario: a check host that does not answer and room here {#deployment/FR-1676/S3}
- **GIVEN** an ssh that exits 255 and a loop host under its CPU ceiling
- **WHEN** a mix command runs
- **THEN** the toolchain's mix runs here as a fallback, `build:fallback:130` is said once and logged with its directory and reason

#### Scenario: the loop's own VM runs here on the seat's build {#deployment/FR-1676/S4}
- **GIVEN** a work tree on the loop host
- **WHEN** `mix lagrange.loop status` runs twice
- **THEN** the seat compiles once and sends its `_build/dev`, and both runs use the toolchain's mix here with that build

#### Scenario: the role's settings and links {#deployment/FR-1676/S5}
- **GIVEN** check hosts `gate@178.0.0.1` and `gate@130.0.0.1`
- **WHEN** the role's template and tasks are read
- **THEN** the settings name both hosts in order, the check-host key, the first host's repositories, `/usr/local/bin/mix`, the ceiling 80, the default slots and their directory, and the tasks link the mix as `/usr/local/sbin/mix` and each loop account's `~/.local/bin/mix`, only with a check host

#### Scenario: a command that reads stdin {#deployment/FR-1676/S6}
- **GIVEN** a work tree on the loop host
- **WHEN** `mix format --stdin-filename F -` style command runs with input on stdin
- **THEN** the seat's command reads that input, and no `.lagrange-mix-stdin` is left here or in the seat

#### Scenario: an agent hook's task never goes to a seat {#deployment/FR-1676/S7}
- **GIVEN** a work tree on the loop host whose tree has no cached build, an older cached build of the same repository, and every seat of the check host busy
- **WHEN** `mix gatehouse.openspec.protected_paths` and then `mix gatehouse.githooks` run
- **THEN** both run here on the older cached build without asking a seat or waiting, no bundle is sent, and nothing is said on stderr

### Requirement: `deployment/FR-1677` - `lagrange-lane-gate` runs a mix gate

`lagrange-lane-gate REPO mix:SPEC < BUNDLE` SHALL run as a light gate:
take a seat, check the bundle out, fetch deps quietly, and run
`lagrange-mix-seat`, which sets HEAD and the index as sent and runs the
command of SPEC in its directory. All the entry prints SHALL go to stderr;
once the command ends, stdout SHALL carry one tar archive of the result
(a bundle of the work tree, index and HEAD the command left, and the build
when SPEC asks for it). A mix gate SHALL join another run only as `deployment/FR-9363` sets, and SHALL
refuse `--detach`, `--commit` and a SPEC that is not base64. A claim
another host sends as its fallback, `--fallback` (`coding-loop/FR-1919`),
SHALL be refused with exit 75, naming the busy share and the ceiling,
while this host's CPU busy share over one second is at or over
`LAGRANGE_MIX_CPU_CEIL_PCT` of `lane-gate-REPO.env` (80); a claim without
it SHALL never test the CPU ceiling. `lagrange-lane-gate REPO seats`
SHALL print, read only, how many seats of REPO a light run could take now:
those holding no lock, none while the idle cores are under the floor.

#### Scenario: a mix gate refuses what it cannot run {#deployment/FR-1677/S1}
- **GIVEN** the entry
- **WHEN** it is asked for `mix:a+b`, or for a mix gate with `--detach`
- **THEN** it exits 2 naming the refusal

#### Scenario: seats counts the seats a light run could take {#deployment/FR-1677/S2}
- **GIVEN** one seat and an idle host, then a loaded host, then a held seat
- **WHEN** `seats` runs each time
- **THEN** it prints 1 of 1 free, then 0, then 0

#### Scenario: a fallback claim is refused at the CPU ceiling {#deployment/FR-1677/S3}
- **GIVEN** a second check host whose CPU is 80% busy and a primary whose seats are busy
- **WHEN** a loop host sends a mix command there with `--fallback`
- **THEN** the entry exits 75 naming the 80% ceiling, nothing runs on its seat, and the loop host says no fallback
