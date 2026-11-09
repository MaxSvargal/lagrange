## Context

`converge-a-loop-host-in-one-command` D6 says an existing clone is only read; D7 says the
setup stamp is written after `setup` exits 0, so a failed setup reruns. The role's
`repo.yml` reads `HEAD`, `origin` and the stamp, then runs the setup when the lock file or
profile changed.

## Decisions

### D6 amendment. An existing checkout may fast-forward, nothing else

The role never resets, cleans or checks out. It does one more thing: when the checkout's
origin is the mirror, `HEAD` is on the row's branch, `git status --porcelain` is empty and
the fetched `refs/remotes/origin/<branch>` is a strict descendant of `HEAD`, it runs
`git merge --ff-only` as the account (`lagrange-as -n`). A fast-forward changes no local
commit and no file a person edited, so it is safe whenever those four hold.

Every other state keeps the checkout and prints one `warning:` naming the reason:
detached `HEAD`, another branch, a dirty worktree, a failed fetch, no such branch on the
mirror, ahead of the mirror, or diverged. A foreign origin keeps its existing warning.

The fetch updates only remote-tracking refs. Under check mode the role does not fetch and
does not merge, so it judges from the refs the checkout already holds.

The step runs before the setup state is read, so a fast-forwarded `mix.lock` makes the
setup due in the same converge.

Rejected: `git pull` (it merges or rebases); resetting a clean checkout to the mirror (it
discards a local commit on a clean tree); failing on a stale checkout (the user rule:
record, do not block).

### D7 amendment. A failed setup is recorded, not raised

The setup task registers its result and sets `failed_when: false`. A non-zero status
prints one `warning:` with the account, the repository and the last five lines of stderr.
The stamp task runs only when the setup ran and exited 0, so a failure leaves the old
stamp, which no longer matches the lock file or profile, and the next converge runs the
setup again. No final assertion fails the converge.

### D8 amendment. The probe names a stamp that is missing or stale

The clone row of `mix host.probe --loop` was `ok` once any stamp existed. It now compares
the stamp with the sha256 of the clone's `mix.lock` and of the host profile, as the role
writes it, and warns when they differ. A missing stamp keeps its warning.

### D9. The probe and the wrapper work on a real host

`lagrange-as` starts with no `/usr/sbin` on `PATH`, so the watches row reads
`/proc/sys/fs/inotify/max_user_watches` instead of calling `sysctl`. The agent CLI installs
under the account's `~/.local/bin`, so `lagrange-as` puts `$HOME/.local/bin` first on `PATH`
on the plain and the mise branch, once. Setup writes the unit's `PATH` from that environment.

### D10. The loop unit follows the row's `watch`

The host profile carries `service: :systemd`, so setup writes the user unit
`lagrange-loop-<checkout name>.service`. The row key `watch` (default false) decides its
state after the setup step: true enables and starts it as the account unless the setup failed
in this converge; false disables and stops it. Both act only when the unit file exists and
its enabled and active state differs. A failed `systemctl` is a `warning:`, not a failure.
The probe adds a `unit:<repo>` row: ok when active, fail when inactive and `watch` is true,
warn when inactive and it is not.

### D11. The unit's environment file is optional

The systemd unit names `~/.config/lagrange/loop.env` as `EnvironmentFile=-`, so a unit
starts when the file is absent and the agent CLI uses its own sign-in. An account that signs
in with a token still puts it in that file. Before, the missing file failed every start with
`Result: resources` on the dev server.

## Enforcement

- `deployment/FR-253/S1` to `S4`: `test/loop_host_checkouts_test.exs`, which runs the
  real role against a temporary bare mirror and real clones, with stubbed `mix` and
  `lagrange-as`.
- `deployment/FR-253/S5`: `test/host_probe_loop_test.exs`, over the stubbed remote.
- The Molecule scenario `loop_host` runs in a container; it is unchanged, because it
  converges a fresh host whose checkout is made by the role.
