## Why

RESHER change 15 (print programs) has three tasks that wait on the check host 178: 2.4, 8.3 and 11.3 need chromium, qpdf and
poppler-utils there and a measurement step in `lagrange-lane-gate` (RESHER lane rs15f-1127; lane brief of gapdrafts-1127, item I).
The host role carries one package list for browser tests: `lagrange_loop_browser_packages`, the system libraries Playwright's
chromium loads, installed only on a host whose rows name `assets`
(`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:77`,
`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/browser_deps.yml:1-25`, `deployment/FR-498`). The Playwright chromium
itself is fetched by `lagrange-browser` for a row's `assets` (`deployment/FR-358`). Nothing installs `qpdf` or `poppler-utils`,
and a product row cannot extend a package list: the list is a role default for every host. The lane gate has the gate kinds
`precommit`, `prepush`, `step:NAME` and `precommit-step:NAME` and no way to run a measurement that prints a number with its host
and date (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:94`).

## What Changes

- **`deployment/FR-1594`: a product row names extra host packages.** A repository row of the inventory may carry `packages: [NAME, ...]`; the host role installs the union of the rows' lists on a host that serves the row, as root, with the same refresh-and-warn behaviour as the browser libraries. RESHER's row lists `qpdf` and `poppler-utils`. Chromium stays with `lagrange-browser` (the Playwright build for `assets`); a row that needs the distribution chromium lists it in `packages:`.
- **`deployment/FR-1595`: `lagrange-lane-gate REPO measure:NAME` runs a row's declared measurement.** The row declares `measures: [NAME: COMMAND]`; the gate runs the command on a seat after the prepare line, outside the heavy queue's test lanes, and prints one line with the host, the UTC date, the tool versions the row names and the command's output; a measurement never writes a verdict.

## Non-Goals

- The print programs themselves (RESHER change 15).
- Installing Playwright's chromium (`deployment/FR-358`, `deployment/FR-498`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-1594`, `deployment/FR-1595` (added); `deployment/FR-1594` extends `deployment/FR-498`.

## Metric

- RESHER change 15 tasks 2.4, 8.3 and 11.3 blocked on host tools: 3 of 3. Target 0, each measured on 178 with a line naming host, date and versions.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/` (defaults, a tasks file, the lane-gate script and its usage line), the inventory schema for repository rows, and `packages/lagrange_host/test`.
