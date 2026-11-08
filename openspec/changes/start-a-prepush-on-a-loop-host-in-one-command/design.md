## Context

The hand command runs as root and sets `HOME`, `XDG_RUNTIME_DIR` and `DOCKER_HOST` for the
unit. Run by the account in `systemd-run --user`, the manager already supplies `HOME` and
`XDG_RUNTIME_DIR`; only `DOCKER_HOST` is set.

## Decisions

### D1. One shared script, per-account settings

The script is a plain file; everything account-specific is in `~/.config/lagrange/prepush.env`,
rendered from the same facts the host profile uses (`lagrange_acct_uid` for the engine socket,
`lagrange_loop_as`, the home), with the clone and log directories as role defaults. A repository
row's `prepush: true` picks the repository, so no uid or path is written in the script.

### D2. The unit does the work, the script returns

`systemd-run --user --collect --unit=lagrange-prepush-<shortsha>` runs `lagrange-as -e -s sh -c`
over the chain; the chain's status is written to a temporary file and moved to `.exit`, so a
waiter never reads a half-written code. The unit itself always ends 0: the code lives in the file.

### D3. One run per account

Before starting, the script lists the account's active `lagrange-prepush-*` units and refuses
with the first one's name and the `--wait` command. A run with the same sha reuses a unit name,
which `--collect` frees once it ends.

### D4. Waiting

`--wait` polls for the exit file. When the unit is no longer active and no file appears, it
reports that the unit ended without one, rather than waiting forever.

## Enforcement

- `deployment/FR-256/S1` to `S4`: `test/loop_host_prepush_test.exs`, the real role and the real
  script over a real bare mirror and clone, with stub `systemd-run`, `systemctl`, `lagrange-as`
  and `mix`.
