## Why

On 2026-11-27 at 06:05Z on 130, `refs/heads/green` of `/srv/git/lagrange.git` was `d0d9980c1` of 2026-11-20, seven days old, and no `lagrange-green` unit was installed (`systemctl list-unit-files | grep green` printed nothing). The forward hook holds `main` at the forward URL while the mirror's green names another commit (`deployment/FR-443`, `packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2:32-51`), so every `main` the mirror received since 2026-11-20 stayed back from the public repository. Nothing said so: the converge removes the loop host's own green units on purpose (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/green_full.yml:11-26`, `deployment/FR-258`) and `prove-green-only-on-the-check-host` (`deployment/FR-1527`, `openspec/changes/prove-green-only-on-the-check-host/specs/deployment/spec.md`) says the check host moves the mirror's green on a pass, but no check asks whether a check host does so for this mirror, and none looks at the age of the ref. The check-host part of the same day's finding is the `checkfwd-1127` draft (not on origin when this was written); this change is the green owner and the age check only. See design.md, Evidence.

## What Changes

- **A mirror whose forward holds main by green names its green's owner (`deployment/FR-1584`).** The estate declares, for each such mirror, the check host that proves it. The check fails when that check host has no `lagrange-green` unit for the mirror, naming mirror and host.
- **A green older than a bound is named.** A check reads the committer time of the mirror's `refs/heads/green`; when it is older than `green_max_age_hours` (36 when unset) and `main` is ahead of it, the check fails naming the sha, the age and the count of `main` commits held back.

## Non-Goals

- Which commit green may name and how a proof moves it: `deployment/FR-1527`, unchanged.
- The hold itself (`deployment/FR-443`): unchanged.
- The check host's own forward and its keys (the `checkfwd-1127` draft).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-1584` (added); it extends `deployment/FR-1527` and `deployment/FR-443`.

## Metric

- Mirrors whose `green` is older than 36 h with `main` ahead and no check naming it: 1 of 1 read on 2026-11-27 (`/srv/git/lagrange.git`, 7 days). Target 0.

## Impact

- The estate check (`mix lagrange.host.check` path of `packages/lagrange_host`), the estate declaration of a mirror's proving check host, and the settings schema row `green_max_age_hours`.
