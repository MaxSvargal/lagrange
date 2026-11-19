## ADDED Requirements

### Requirement: `deployment/FR-415` - the loop host lets its accounts' browser create a user namespace and nothing else

The `loop` play SHALL write `/etc/apparmor.d/<loop product>-browser`
and load it in the kernel. The profile SHALL grant `userns` to the
Playwright browser binary `.cache/ms-playwright/chromium_headless_shell-*/chrome-headless-shell-linux64/chrome-headless-shell`
under the home of the loop owner and of each account in
`lagrange_loop_claude_accounts`, and SHALL attach no other path, no
wildcard home and no `**` pattern. It SHALL leave
`kernel.apparmor_restrict_unprivileged_userns` at 1. After the converge
the browser SHALL start with its sandbox enabled as each such account when
the binary exists, and the play SHALL fail naming the account and the
browser's error when it does not. The profile SHALL be rewritten when an
account is added or retired, and a second converge with nothing changed
SHALL report no changed task.

#### Scenario: the profile names the accounts' browser path and no other {#deployment/FR-415/S1}
- **GIVEN** a loop declaration with owner `dev1` and a pool account `dev2`, whose homes are `/home/dev1` and `/home/dev2`
- **WHEN** the browser profile is rendered
- **THEN** its attachment paths are exactly the two `chrome-headless-shell` paths under those homes, it contains `userns,` once, and it holds no `/**`, no `/home/*` and no bare `/usr` path

#### Scenario: the browser starts sandboxed as a loop account and nowhere else {#deployment/FR-415/S2}
- **GIVEN** a clean Ubuntu 24.04 host with `kernel.apparmor_restrict_unprivileged_userns` at 1 and a binary at the browser path of `dev1` that creates a user namespace on start
- **WHEN** `mix host.converge` runs, then runs again
- **THEN** that binary starts as `dev1` with exit 0, the same binary copied to any other path fails with the kernel's denial, the sysctl still reads 1, and the second run reports `changed=0` for every task
