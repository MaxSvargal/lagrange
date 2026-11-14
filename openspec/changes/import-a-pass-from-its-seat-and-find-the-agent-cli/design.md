## Context

See proposal.md, Why. `lagrange-prepush` writes `prepush-<sha8>.seat` beside
the log and exit file when it starts a run, and `seat_clone/1` maps a seat to
`$PREPUSH_CLONE` (seat 1) or `$PREPUSH_CLONE-<n>`. `Gatehouse.PassImport`
reads a remote `_build/<gate>.passed` over ssh from a fixed `TARGET:PATH`;
`Gatehouse.Handback.Host` passes the configured `host.path`, the seat 1
clone. `Lagrange.Loop.Rehearsal.version/1` calls
`System.find_executable/1` on the bare name `claude`, which reads only PATH.

## Goals / Non-Goals

Goals: every caller that imports a host prepush pass reads the clone the run
used; a rehearsal on the loop host finds the CLI with the PATH of a
non-interactive ssh command. Non-Goals: see proposal.md.

## Decisions

### D1. The host names the checkout

`lagrange-prepush --checkout SHORTSHA` prints `seat_clone "$(unit_seat ...)"`
for the run whose `.seat` file exists and exits 2 naming the sha when none
does. `--wait` prints `checkout: <clone>` as its last line before it exits
with the run's code. The host script is the one owner of the seat-to-clone
map, so no caller copies `seat_clone/1`.

Alternative: `passed.import` reads `~/loops/logs/prepush-<sha8>.seat` over
ssh and builds the clone path itself. Rejected: the log directory and the
clone naming are the role's settings (`prepush.env`), which a gatehouse
caller would have to duplicate.

### D2. The import resolves before it reads

`--from-prepush SSH_TARGET` runs `ssh SSH_TARGET lagrange-prepush --checkout
<sha8>` and then calls `PassImport.import_pass/5` with the printed path. A
failed resolution exits 1 naming the ssh command and its output and writes
nothing. `--from TARGET:PATH` stays as it is. The handback resolves the same
way when the host prints a checkout, and falls back to `host.path` when the
host's `lagrange-prepush` has no `--checkout` (an older role), so a host not
yet converged behaves as today.

### D3. The rehearsal adds one directory

`version/1` tries `System.find_executable(name)`, then
`Path.join([System.user_home!(), ".local/bin", name])` when the name has no
slash and that file is executable. The refusal names PATH and that directory.
An absolute `:executable` is used as given. `$HOME/.local/bin` is the
directory `lagrange-as` (`toolchain` role) leads PATH with, so the loop's
units and the rehearsal resolve the same CLI.

Alternative: the host role writes a PATH line into each account's
`~/.bashrc` above the interactive guard. Rejected for this change: it edits a
file the account owns, and every other remote command already has
`lagrange-as` for the loop's environment.

## Reuse record

- `seat_clone/1` and `unit_seat/1` in `lagrange-prepush`: reused for
  `--checkout`, no second map.
- `Gatehouse.PassImport.import_pass/5` and its `:runner` seam: reused; the
  resolution only computes the path it receives.
- `Gatehouse.Handback.Host.ssh/3`: reused for the resolving call.
- `lagrange-as` (`toolchain` role): its `$HOME/.local/bin` is the directory
  D3 adds; not called, because a rehearsal runs inside `mix`, not through it.
- `Lagrange.Loop.Preflight` tool lookup: read; it checks product tools on
  PATH, not the agent CLI, so it stays as it is.

## Enforcement

`deployment/FR-385` is graded by `loop_host_prepush_test.exs` with a fake
`systemctl` and seat files; `testing/FR-1285` by a gatehouse test with a fake
ssh runner; `coding-loop/FR-420` by a rehearsal test with a temporary HOME
holding a fake CLI and a PATH without it.

## Risks / Trade-offs

- [A run whose `.seat` file was removed by a log cleanup] → `--checkout`
  exits 2 naming the sha, and `--from TARGET:PATH` still works by hand.
- [A different `claude` in `~/.local/bin` than the one on the loop's PATH] →
  the loop units put the same directory first, so both pick the same file.
