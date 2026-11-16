## Why

The loop host `dev1` (Ubuntu 24.04.5 LTS) cannot start the browser a
product's browser tests use. Read-only checks on 2026-11-16 found:

- `sysctl kernel.apparmor_restrict_unprivileged_userns` reads `1`.
  `deployment/FR-015` and `deployment/FR-247` keep it at 1 on purpose (`packages/lagrange_host/priv/ansible/roles/confinement/defaults/main.yml:16`).
- The browser is the Playwright `chromium-headless-shell` that
  `lagrange-browser` (role `loop_host`, `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-browser:37`) installs as the
  loop account. On `dev1` it is
  `/home/dev1/.cache/ms-playwright/chromium_headless_shell-1248/chrome-headless-shell-linux64/chrome-headless-shell`.
- Started as `dev1` with `--headless --dump-dom about:blank`, it aborts
  with `FATAL: No usable sandbox! If you are running on Ubuntu 23.10+ ...
  disabled unprivileged user namespaces with AppArmor` and dumps core.
  With `--no-sandbox` it starts, which proves the restriction is the only
  cause.
- `/etc/apparmor.d` holds `lagrange-loop-bwrap`, `lagrange-loop-unshare`
  and Ubuntu's `chrome`, which grants `userns` to
  `/opt/google/chrome/chrome` alone. No profile attaches the Playwright
  binary, so the kernel denies it `userns`.

Chromium documents the same remedy:
https://chromium.googlesource.com/chromium/src/+/main/docs/security/apparmor-userns-restrictions.md.
The owner decided on 2026-11-16: the role that installs the browser also
installs an AppArmor profile that allows `userns` for that browser's path
only, and the browser runs sandboxed. `--no-sandbox` and
`sysctl kernel.apparmor_restrict_unprivileged_userns=0` are rejected: the
first removes the browser's isolation, the second grants `userns` to every
binary on the host (the same reason `deployment/FR-015/S2` gives for bwrap).

## What Changes

- The `loop_host` role writes `/etc/apparmor.d/<loop product>-browser`, a
  profile that grants `userns` to the Playwright
  `chrome-headless-shell` of each loop account (the loop owner and the
  accounts of `lagrange_loop_claude_accounts`) and to no other path, loads
  it in the kernel, and reads back that the browser starts sandboxed.
- The profile follows `<loop product>-bwrap`: `flags=(unconfined)`,
  `userns,`, and `include if exists <local/...>`.
- Browser revisions need no new converge: the profile matches
  `chromium_headless_shell-*` under each account's own cache directory.

## Non-Goals

- `--no-sandbox` or any change to the flags a product passes to the browser.
- Changing `kernel.apparmor_restrict_unprivileged_userns`, or any sysctl.
- Granting `userns` to Chrome, Chromium or Firefox builds other than this
  Playwright shell; Ubuntu's own profiles stay as they are.
- Installing the browser's shared libraries (`lagrange-browser` still only
  names them).
- Hosts that are not loop hosts, and changes in a product repository
  (RESHER's Wallaby setup).
- Changing dev1 by hand: the converge is the only writer.

## Capabilities

### New Capabilities

### Modified Capabilities
- `deployment`: new `deployment/FR-415`. The loop host grants `userns` to
  the loop accounts' browser binary alone.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/`: a new task file
  and template, one `include`/`import_tasks` line in `tasks/main.yml`.
- `packages/lagrange_host/test/`: one role test and one molecule scenario
  extension.
- Hosts: one new file under `/etc/apparmor.d` and one loaded profile on
  each converged loop host.

## Consumers

- RESHER: `docs/agents/testing.md` and its Wallaby browser tests, which run
  on `dev1` and `dev2` and fail today with `No usable sandbox`; they run
  sandboxed after one converge.
- Lagrange: `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/main.yml`
  gains the profile tasks, and every product's loop host reads one pattern for
  every tool that needs `userns`.

Cost: one template, one task file, one include line, one role test and one
molecule assertion.

Escape hatch: delete `/etc/apparmor.d/<loop product>-browser` and
`apparmor_parser -R` it; the browser then fails to start as it does today.
Nothing else changes.
