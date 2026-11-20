## Context

Ubuntu 24.04 denies `userns` to any unprivileged binary that no AppArmor
profile names (`kernel.apparmor_restrict_unprivileged_userns=1`). Chromium
needs it for its zygote sandbox. The loop host already solves the same
problem for `bwrap` and `unshare` with one profile file each in role
`confinement`, written from a template, loaded with `apparmor_parser -r -W`,
read back by running the tool as the account (`deployment/FR-015`,
`deployment/FR-247`). The browser is installed per account, by
`lagrange-browser`, under `<home>/.cache/ms-playwright`
(`PLAYWRIGHT_BROWSERS_PATH`), so its path depends on the account's home and
on the Playwright revision.

## Goals / Non-Goals

**Goals:** a product's browser tests start the pinned Playwright browser
sandboxed on every loop host, with the host-wide restriction intact.

**Non-Goals:** see proposal.md.

## Decisions

### D1. A `loop_host` profile, not a `confinement` one

The path exists only on loop hosts and is owned by the role that installs
the browser, so the profile lives in `loop_host`:
`templates/loop-browser.j2` and `tasks/apparmor_browser.yml`, included from
`tasks/main.yml` after the confinement profiles and before the repository
tasks that run `lagrange-browser`. The file is
`/etc/apparmor.d/<loop product>-browser`, profile name
`<loop product>-browser`.

### D2. Attach by exact per-account path with a revision wildcard

The template emits one attachment, an AppArmor alternation over the homes
the play already resolves by `getent` for the owner and the pool accounts:

```
profile lagrange-loop-browser {/home/dev1,/home/dev2}/.cache/ms-playwright/chromium_headless_shell-*/chrome-headless-shell-linux64/chrome-headless-shell flags=(unconfined) {
  userns,
  include if exists <local/lagrange-loop-browser>
}
```

`*` does not cross `/` in AppArmor, so a revision bump keeps matching and a
file elsewhere does not. Rejected: `/home/*/...` (any account, including
serve and tenant accounts, would qualify), a profile per revision (every
Playwright bump would need a converge before the browser starts), and
attaching `/usr/bin/**` style paths.

`flags=(unconfined)` follows `<loop product>-bwrap`: the profile grants one
capability and confines nothing else. The browser's own sandbox is what
confines its renderers; a second mechanism arguing about the same boundary
is what the bwrap profile's comment rejects. Ubuntu's `chrome` profile is
the same shape.

### D3. Load and read back

The tasks write the file when its hash changed, run
`apparmor_parser -r -W` only when the profile is not loaded or the file
changed, and assert the name appears in
`/sys/kernel/security/apparmor/profiles`. A read-back then runs
`chrome-headless-shell --headless --dump-dom about:blank` as each account
through `lagrange-as -n` when its binary exists, and asserts exit 0 and no
`No usable sandbox` in the output, the same way `apparmor_bwrap.yml` reads
back bwrap. A missing binary (browser not installed yet) skips that account
with a named warning, because `lagrange-browser` runs later in the same
play; a second converge then reads it back. The sysctl read-back of
`apparmor_bwrap.yml` already asserts the restriction stays at 1.

### D4. Enforcement

- `deployment/FR-415/S1`: an ExUnit role test renders the template with
  two homes through a local ansible play (the `apparmor_foreign_test.exs`
  pattern) and asserts the attachment paths and the absence of wildcards
  that widen it. Widening the path to `/home/*` or `/**` fails it.
- `deployment/FR-415/S2`: the `loop_host` molecule scenario puts a copy of
  `/usr/bin/unshare` at the browser path, runs `unshare --user true` there as
  `dev1`, and runs a copy at another path, which must fail.

### Reuse record

| Candidate | Use |
|---|---|
| `confinement` `product-bwrap.j2`, `apparmor_profiles.yml` load and read-back tasks | Pattern copied; `apparmor_profiles.yml` itself not reused, it hard-codes the bwrap and unshare names. |
| `apparmor_bwrap.yml` read-back and sysctl assertion | Reused for the sysctl; the browser read-back copies its shape. |
| `lagrange-as -n ACCOUNT` | Reused to run the browser as the account. |
| `test/apparmor_foreign_test.exs` local-play harness, `test/host_loop_molecule_test.exs` | Extended. |
| Ubuntu `/etc/apparmor.d/chrome`, Chromium's userns doc | Profile shape. |
| `lagrange-browser` | Unchanged; the binary path is read from where it installs. |

## Risks / Trade-offs

- [The account owns the file the profile names, so it can replace the
  browser with another binary that then gets `userns`] -> the account is
  the loop actor and already runs arbitrary code with `userns` through
  `bwrap`; no new boundary is crossed. Recorded here, not mitigated.
- [Profile and binary arrive in the wrong order] -> the profile is written
  before `lagrange-browser` runs and attaches by path, so no restart is
  needed; the read-back runs after the browser step and warns, not fails,
  while the binary is absent.
- [A Playwright layout change moves the binary] -> S2 and the live read-back
  go red, which is the signal.

## Migration Plan

One converge of each loop host adds the file and loads the profile. Rollback
is removing the file and `apparmor_parser -R` it; the browser then fails as
it does today.
