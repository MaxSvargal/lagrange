## Why

RESHER prints PDFs with a Chrome it finds on the PATH (`lib/resher/printing/pdf/chromic.ex` looks for `chromium`, `chromium-browser`, `google-chrome`, `chrome`; RESHER repository, not read here, named by the lane brief of gapdrafts2-1127). On Ubuntu 24.04 the `chromium` deb is a shim that installs a snap, and the check host 178 has no snapd, so the test cannot start a browser there. The host role installs only the system libraries of Playwright's chromium (`lagrange@493844003:packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:77`) and Playwright's own browser, which sits under an account's home as `chrome-headless-shell` (`lagrange@493844003:packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:286`), not under a name a product looks for. `deployment/FR-1594` (`put-print-tools-on-the-check-host-and-measure-a-print`, approved) lets a row name apt packages; none of the three Chrome sources is an apt package of the stock Ubuntu index. The base role's knob `lagrange_base_host_packages` (`lagrange@493844003:packages/lagrange_host/priv/ansible/roles/base/defaults/main.yml:33`) is the same: package names only.

## Evidence

- 2026-11-27, check host 178 (Ubuntu 24.04, no snapd): `chromium` is the snap shim, so no `chromium` binary runs (lane brief of gapdrafts2-1127).
- `lagrange@493844003:openspec/changes/prepare-browser-tests-on-every-gate-host/proposal.md:7-9`: on 2026-11-21 `chrome-headless-shell` exited 127 for a missing shared library; `deployment/FR-498` installs the libraries a Chrome loads, so any of the options below reuses them.
- `lagrange@493844003:openspec/changes/let-the-loop-browser-sandbox-under-apparmor/specs/deployment/spec.md:3`: the browser's user namespace is allowed by a profile that attaches by exact path; a Chrome in a new path needs its own.

## What Changes

- **`deployment/FR-1609`: a repository row declares a headless browser.** `headless_browser: {source: chrome_for_testing, version: V, sha256: H, command: NAME}`. The host role downloads the Chrome for Testing linux64 archive of version V, verifies H before unpacking, unpacks it under a versioned directory of the host and links `NAME` (default `chrome`) into a directory on the account's PATH. A mismatch fails the converge naming both hashes and installs nothing.
- **`deployment/FR-1610`: the converge starts it and the sandbox is allowed.** The role loads an AppArmor profile for the unpacked path as `deployment/FR-415` does for Playwright's, and reads the browser back as each account (`NAME --headless --dump-dom about:blank`); a failure is a `fail` row of the host probe naming the library or the profile.

## Options and recommendation

| | Google apt repository, key pinned | Chrome for Testing archive, sha256 pinned | Debian chromium |
|---|---|---|---|
| Version control | Repository serves the latest stable; an apt pin holds an old version only while Google keeps it in the pool | Exact version V, byte-identical on every host | Debian's current build; Ubuntu 24.04 and Debian libraries differ |
| Supply chain | One third-party key to trust, trusted for any package it signs | Only the archive whose hash is in the row | Debian archive key plus mixed-release apt pinning |
| Needs snapd | No | No | No |
| Effort | Source, key and pin tasks; reprobed after each upstream release | One download task; the row changes to bump | Release-mixing is fragile; the dependency set breaks on upgrade |
| Updates | Silent drift to a new Chrome | Only by a reviewed row change | Silent |

Recommendation: the Chrome for Testing archive with a pinned sha256. A test browser that drifts under a green gate is a false red nobody can reproduce; the pin gives the product and the check host the same bytes, needs no apt source and no key, and the archive carries the shared libraries' needs already met by `deployment/FR-498`. Cost: Google publishes no checksum, so the bump takes one `sha256sum` of the downloaded archive in the pull request that changes the row, and no security fix arrives without such a change.

## Non-Goals

- Playwright's browser: `deployment/FR-358`, `deployment/FR-498`.
- The apt knob: `lagrange_base_host_packages` stays package names.
- Installing the product's PDF tools: `deployment/FR-1594`.
- Other releases than Ubuntu 24.04.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-1609`, `deployment/FR-1610` (added); they extend `deployment/FR-1594` and `deployment/FR-415`.

## Metric

- Check-host tests that need a Chrome from the PATH and cannot start one: RESHER printing tests, 1 suite on 178. Target 0, measured by the `fail`-free browser row of the host probe.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/` (defaults, a tasks file, the AppArmor profile template, the probe), the row schema and `packages/lagrange_host/test`.
