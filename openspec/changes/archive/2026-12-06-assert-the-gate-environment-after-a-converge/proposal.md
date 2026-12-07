## Why

The first prepush runs on the check host 178.172.172.255 (2026-11-20)
failed three times on the host, not on the code, and each was found by
reading a red gate and fixed by hand:

1. `phx_new` was missing where a run under the pinned toolchain looks for
   it. mise sets `MIX_HOME` to `/opt/mise/installs/elixir/<ver>/.mix` for
   `lagrange-as`
   (`packages/lagrange_host/priv/ansible/roles/toolchain/templates/lagrange-as.j2:82`),
   so an archive in the account's `~/.mix` is not seen.
2. git 2.43 started a test's new repository on `master`, and tests that
   name `main` failed.
3. The locale was latin1, so a BEAM printing Cyrillic crashed in
   `io:put_chars`. The fix lives as a row's `env` (`LANG`, `LC_ALL`,
   `ELIXIR_ERL_OPTIONS: "+fnu"`) in each host repository's
   `inventory/group_vars/all/loop.yml`, copied to 130 and 178 by hand
   (decision 2026-11-10, "resher loop row env").
4. RESHER's tests need `RESHER_TEST_PG=container` and a Docker engine the
   gate's account reaches; on 178 the row env was missing and nothing said
   so before the first run.

`run-loop-checks-on-a-check-host` patches 1 and 2 (`deployment/FR-470`,
`deployment/FR-473`) and 4's env (`deployment/FR-458`). Each patch fixes
one cause; the next host-side cause is still found by a red gate. This
change makes the converge check, once it has run, what the gates rely on,
so a host fault is named by the converge with its fix, before any run.

## What Changes

- **A host's locale is UTF-8 system-wide (`deployment/FR-485`).** The
  toolchain converge writes `LANG=C.UTF-8` into `/etc/default/locale`,
  which login sessions and the user managers that start the gate units
  read, so no row needs a locale in its `env`.
- **A loop host converge ends by checking the gate environment
  (`deployment/FR-486`).** As the loop owner, the account every gate on
  the host runs as, through `lagrange-as` as a gate runs: `mix archive`
  lists hex, and `phx_new` when the toolchain installs it; the pinned BEAM
  under the system locale reports a `utf8` filename encoding; git's
  `init.defaultBranch` is `main`; and each repository row's
  `probe`, run with the row's `env`, exits 0. Every failed check is named
  with the account and its fix, and the converge fails.

## Impact

- `packages/lagrange_host`: the `toolchain` role (the locale file) and the
  `loop_host` role (a check task file at the end of its run).
- A repository row may carry `probe`, a shell command; RESHER's rows set
  `probe: docker info` beside `RESHER_TEST_PG: container`.
- The host repositories can drop `LANG`, `LC_ALL` and `ELIXIR_ERL_OPTIONS`
  from their rows once this lands; that edit is theirs.

## Non-Goals

- Repairing a failed check. The converge already installs the archives,
  the locale and the git default; a check that fails after it names the
  fix for a person or the next converge.
- Hermetic test services: `run-every-gate-in-one-reference-environment`
  removes ambient services from the gates; a row's `probe` only checks
  that what the row's tests need is reachable.
- The row env reaching the lane-gate unit: `deployment/FR-458`.
