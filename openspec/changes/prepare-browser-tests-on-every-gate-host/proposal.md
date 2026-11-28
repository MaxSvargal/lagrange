## Why

A product with browser tests cannot pass its prepush on a check host. On 2026-11-21 RESHER's `mix prepush` through `lagrange-lane-gate resher prepush` on the check host 178.172.172.255 failed with `playwright: no Playwright package in ./assets/node_modules/playwright (npm ci in assets)`. The lane gate cleans the seat clone with `git clean -fdxq -e deps -e _build` and runs only `mix deps.get` before the gate (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:723`). Once `npm ci` ran by hand, Playwright's `chrome-headless-shell` exited 127 because the host lacked libnspr4, libnss3, libatk-1.0, libatk-bridge-2.0, libXcomposite, libXdamage, libXfixes, libXrandr and libasound. `lagrange-browser` only warns about those libraries, and the sandbox read-back in `apparmor_browser.yml` passes a browser that fails to load them.

## Evidence

- 2026-11-21, check host 178, RESHER prepush: the lane gate log ends on the Playwright error above. `lagrange-prepush` already keeps `<assets>/node_modules` out of its clean and runs `lagrange-browser` for a row's `assets` (`deployment/FR-358`); the lane gate did neither.
- 2026-11-21, same host: `chrome-headless-shell --headless` exited 127 with `error while loading shared libraries: libnspr4.so`.

## What Changes

- The lane gate reads the row's `assets` from its settings, keeps `<assets>/node_modules` across runs, and runs `lagrange-browser` in the seat clone after `mix deps.get` and before the gate, so `npm ci` runs only when the lock file changed (`deployment/FR-496`).
- The `loop_host` role installs, as root, the system libraries Playwright's chromium loads when any repository row of the host names `assets`. Once they are installed, a browser that still lacks a library fails the sandbox read-back (`deployment/FR-498`).
- `mix host.probe --loop`, and so the probe each converge of a loop or check host ends with, starts the installed headless shell once when a row names `assets`. A missing shared library is a `fail` row naming it, with the converge as the next step (`deployment/FR-499`).

## Non-Goals

- Running `playwright install-deps` itself: it needs root inside the account's run and reaches the network at gate time. The package list lives in the role defaults instead.
- Releases other than Ubuntu 24.04 out of the box: their package names differ (no `t64` suffix), and the inventory sets `lagrange_loop_browser_packages` for them.

## Impact

`packages/lagrange_host`: the `loop_host` role (`lagrange-lane-gate`, `lane-gate.env.j2`, `browser_deps.yml`, `apparmor_browser.yml`, defaults), `LagrangeHost.LoopProbe` and `priv/bin/probe-loop.sh`.

## Consumers

- RESHER, prepush on the check host through `lagrange-lane-gate` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:723`): its row's `assets: assets` now prepares the browser in each seat clone, and the converge installs the libraries.
  Cost: the first run per seat and lock file runs `npm ci` and the Playwright install, minutes once.
  Escape hatch: drop `assets` from the row, and the gate prepares nothing, as before.
- Every loop or check host whose rows name `assets` (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/browser_deps.yml`): one converge installs about 25 apt packages.
  Cost: about 60 MB of libraries and fonts.
  Escape hatch: set `lagrange_loop_browser_packages: []` in the inventory.
