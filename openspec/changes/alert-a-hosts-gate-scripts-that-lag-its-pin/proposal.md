## Why

A host can run lane-gate scripts hours older than the Lagrange commit its host repository pins, and nothing alerts.
The converge writes the commit it deployed into `lagrange-gate.stamp` beside `lagrange-lane-gate`, only in the run of
the `lane_gate` tag (`deployment/FR-1603`,
`openspec/changes/keep-each-hosts-platform-pin-at-main/specs/deployment/spec.md:44`;
`lagrange@f76548c73:packages/lagrange_host/priv/ansible/roles/loop_host/tasks/checkouts.yml:109` to `:116`). Two
readers exist and neither alerts on this:

- The host canary reads the stamps of its host and its check hosts against the landed `main` and prints `DRIFT`, but
  only for a landing that touches `packages/lagrange_host/priv/ansible`, only in its output, log and row note, and
  "drift never changes the row's status" (`deployment/FR-1604`,
  `openspec/changes/keep-each-hosts-platform-pin-at-main/specs/deployment/spec.md:65`;
  `lagrange@f76548c73:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-canary:19` to `:24`).
- The health pass alerts on a deployed Lagrange commit that `green` moved past over two hours ago (`coding-loop/FR-1915`,
  `openspec/changes/deliver-every-landed-fix-to-its-hosts/specs/coding-loop/spec.md:3`), but it reads the host's source
  record, the checkout's `HEAD` and the product pins, of its own host only, never a role stamp
  (`lagrange@f76548c73:packages/lagrange_loop/lib/lagrange/loop/health_pass/delivery.ex:42` to `:45`). A converge that
  writes the source record and then hangs in the `lane_gate` tag leaves the stamp behind with no finding.

`deployment/FR-1601` names the pin's lag behind `main` at converge time, which does not help when the converge itself
is what hangs.

## Evidence

Reported to this lane for host 130 on 2026-12-06 (the host was not read from this lane):

- `/usr/local/bin/lagrange-gate.stamp` stayed at `4e546820f`, a script without `--fallback`, for hours after `main`
  moved.
- The converge of its `lane_gate` tag hung: the role's setup called the `lagrange-mix` shim. Lane lgseatmix-1206 fixed
  that cause.
- Nothing alerted.

Specs and open changes checked first: the three requirements above; no open draft reads a role stamp against the host
repository's pin (`mix gatehouse.openspec.related "lane gate stamp pin drift alert loop health watch"`, 2026-12-06).

## What Changes

- **The health pass compares each host's role stamp with the host repository's pin (`coding-loop/FR-2120`).** For its
  own host (the stamp file) and each check host it gates on (the stamp the `lagrange-lane-gate` usage line names, as
  `deployment/FR-1604` reads it), it reads the deployed stamp, and it reads the pin: the `lagrange` entry of the
  `mix.lock` of the host repository the `health: [host_repo:]` setting names, else the commit of the host's source
  record.
- **A lag over the bound is one alert.** A stamp that lacks the pin, missing, or not known to the checkout, for longer
  than `stamp_lag_hours` (1) since the host repository's commit that set the pin, is one `delivery:stamp:HOST` alert
  item of `coding-loop/FR-1617` naming the host, the stamp, the pin and the age; it closes when the stamp holds the pin.
- **An unread host is said, not alerted.** A host that does not answer is named in the pass's log as unknown, as the
  canary does; after three passes in a row unknown it becomes the same alert with the stamp "unknown".

## Non-Goals

- Converging the host: the alert names the act (`mix host.converge --tags lane_gate`), a person or the steward runs it.
- Comparing with `main` or `green`: `deployment/FR-1604` and `coding-loop/FR-1915` keep those.
- Stamps of roles other than `lane_gate`: they get one when a role writes one.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2120` (added).

## Metric

- Hours from the pin's move to the first alert or the stamp's catch-up, per host, from the alert items. Baseline: hours
  with no alert (host 130, 2026-12-06). Target: an alert within `stamp_lag_hours` plus one health-pass period.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/health_pass/delivery.ex` (the stamp reading and finding), `health_pass.ex`
  (the `host_repo:` and `stamp_lag_hours` settings).
- No role change: the stamp and the usage line exist.
- Users: an operator learns within about an hour that a host's gate scripts are behind its pin, with the host, both
  commits and the converge to run, instead of finding it from a failing lane.
