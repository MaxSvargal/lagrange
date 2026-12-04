## Why

A lane-gate seat on a loop host runs a product's prepush, but it does not give the suite what the product's production host gives a release. On 2026-11-23 Reelsberry's first prepush on host 217 (the first Linux host to run its suite) failed on three gaps no converge closed. Each was fixed by hand or by skipping tests, so the confined media tests now run nowhere (MEASURED, `## Evidence`). The loop play installs only `lagrange_loop_browser_packages` (`packages/lagrange_host/priv/ansible/roles/base/tasks/base_packages.yml:16`).

## Evidence

- 2026-11-23, host 217, run `20261123T033102Z-8015`:
  - `ffmpeg is not installed` (Reelsberry's guide fixtures). The loop_host role installs only `lagrange_loop_browser_packages`. ffmpeg was added by hand as `lagrange_base_host_packages: [ffmpeg]` in the host repository.
  - Every real ffmpeg run returned `{:failed, :tool_unconfined, %{part: :limits, detail: "no cgroup_base is configured"}}`. The seat unit is started by `systemd-run --user` without `Delegate=yes` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:868`), and no row sets `REELSBERRY_CGROUP_BASE`. Reelsberry now skips those tests unless the variable is set (Reelsberry `57303ba`), so `reelsberry/FR-036/S1`, `FR-094/S1` and `FR-038/S2` are graded on no host.
  - Reelsberry's own `keep-media-work-within-the-host` (archived 2026-11-12, tasks 1) records the same gap for the release slot unit: it has no delegated cgroup either.
- 2026-11-23, host 217, run `20261123T041542Z-45205`: the Lagrange prepush failed `tree_guards` on `could not write ... .git/lagrange-test-durations/...: permission denied`.
  - The owner's `user@1000.service` had started on 2026-11-19, before the converge added `loop` to `loopers`, so every seat unit ran without the group that owns `/srv/git/*.passes`.
  - A hand `systemctl restart user@1000.service` fixed it.

## What Changes

- A loop repository row takes `packages:`, the apt packages its suite needs on a seat. The loop play adds them to `lagrange_base_extra_packages`, the way registered manifests' `packages:` are added (`deployment/FR-405`).
- A row takes `cgroup: true`. Its seat units start with `Delegate=yes` and a leaf for the gate's own processes, and the row's `env` gets the delegated subtree's path under the name the row gives (`cgroup_env:`, for Reelsberry `REELSBERRY_CGROUP_BASE`).
- When the converge adds the loop owner to a group, it restarts the owner's user manager once no seat or loop unit of the owner is running, and the read-back checks the manager's groups.

## Non-Goals

- A delegated cgroup for the production release slot. That is the product host role's change, which can reuse the same leaf layout.
- Running confined tests on macOS.

## Impact

`packages/lagrange_host` (`loop_host` role defaults, the `lagrange-lane-gate` script, the converge read-back).

## Consumers

- Reelsberry on host 217: `packages: [ffmpeg]` and `cgroup: true, cgroup_env: REELSBERRY_CGROUP_BASE` on its row in `lagrange_loop_repos` (`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml`), and its confined media tests run in every prepush again.
  Cost: one converge.
  Escape hatch: leave `cgroup` off; the tests skip as now.
- Axonn and Lagrange on the same host: no row change. Their seats keep the `loopers` group after a converge adds it.
