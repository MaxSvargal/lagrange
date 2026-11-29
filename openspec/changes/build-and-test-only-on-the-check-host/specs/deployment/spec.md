## ADDED Requirements

### Requirement: `deployment/FR-1676` - the loop_host role makes `lagrange-mix` the mix of a loop host with a check host

With `lagrange_loop_check_hosts` set, the loop_host role SHALL install
`lagrange-mix` and link it as `mix` first on every PATH of the host:
`/usr/local/sbin/mix` (before the toolchain's `/usr/local/bin` in sudo's
`secure_path`, in systemd's and in the login PATH) and `~/.local/bin/mix`
of each loop account (before mise's shims). Its settings SHALL name the
first check host, the check-host key and the toolchain's mix.
`lagrange-mix` SHALL send the work tree as one git bundle over its merge
base with main (HEAD, the index as a commit, the work tree as a commit,
never `_build` or `deps`) with the command's directory, arguments, Mix and
Gatehouse environment and git identity, to `lagrange-lane-gate REPO
mix:SPEC` on the check host. It SHALL stream the output, exit with the
command's status, apply only the files the command changed, set the index
it left and, when it committed, move HEAD to its commit. A refusal for
busy seats SHALL make it wait and say so once; ssh's 255 before a seat
took the run SHALL make it run the toolchain's mix here with
`build:fallback:130` on stderr and a line in
`$XDG_STATE_HOME/lagrange/build-fallback.log`. `mix lagrange.loop` SHALL
run the toolchain's mix here on the seat's build of the same tree and env,
cached by tree.

#### Scenario: a command that commits moves HEAD here {#deployment/FR-1676/S1}
- **GIVEN** a work tree on the loop host
- **WHEN** a mix command commits on the seat
- **THEN** HEAD here is that commit, over the HEAD it had, with this account's git identity, and the tree is clean

#### Scenario: a run waits for a busy seat {#deployment/FR-1676/S2}
- **GIVEN** a check host whose first answer is exit 75 for busy seats
- **WHEN** a mix command runs
- **THEN** the shim says once that it waits, asks again, and the command runs on the seat, never here

#### Scenario: a check host that does not answer {#deployment/FR-1676/S3}
- **GIVEN** an ssh that exits 255
- **WHEN** a mix command runs
- **THEN** the toolchain's mix runs here as a fallback, `build:fallback:130` is said once and logged with its directory and reason

#### Scenario: the loop's own VM runs here on the seat's build {#deployment/FR-1676/S4}
- **GIVEN** a work tree on the loop host
- **WHEN** `mix lagrange.loop status` runs twice
- **THEN** the seat compiles once and sends its `_build/dev`, and both runs use the toolchain's mix here with that build

#### Scenario: the role's settings and links {#deployment/FR-1676/S5}
- **GIVEN** a check host `gate@178.0.0.1`
- **WHEN** the role's template and tasks are read
- **THEN** the settings name that host, the check-host key and `/usr/local/bin/mix`, and the tasks link the mix as `/usr/local/sbin/mix` and each loop account's `~/.local/bin/mix`, only with a check host

### Requirement: `deployment/FR-1677` - `lagrange-lane-gate` runs a mix gate

`lagrange-lane-gate REPO mix:SPEC < BUNDLE` SHALL run as a light gate:
take a seat, check the bundle out, fetch deps quietly, and run
`lagrange-mix-seat`, which sets HEAD and the index as sent and runs the
command of SPEC in its directory. All the entry prints SHALL go to stderr;
once the command ends, stdout SHALL carry one tar archive of the result
(a bundle of the work tree, index and HEAD the command left, and the build
when SPEC asks for it). A mix gate SHALL never join another run, and SHALL
refuse `--detach`, `--commit` and a SPEC that is not base64.

#### Scenario: a mix gate refuses what it cannot run {#deployment/FR-1677/S1}
- **GIVEN** the entry
- **WHEN** it is asked for `mix:a+b`, or for a mix gate with `--detach`
- **THEN** it exits 2 naming the refusal
