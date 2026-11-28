## Why

From 2026-11-20 to 2026-11-28 `refs/heads/green` of `/srv/git/lagrange.git` stayed at `d0d9980c1` (committed 2026-11-20 15:56Z) while `main` moved 1442 commits ahead of it, and every nightly whole proof of Lagrange in that time was red: eight `green-full` verdict rows of repo `lagrange` in `/var/lib/lagrange/verdicts/stream.jsonl` on 130, all `red`, none `green`. Nobody noticed for 8 days; the lane lggreen-1128 was started by hand on 2026-11-28. Each red was written where a reader could find it (the verdict stream, `deployment/FR-359`; the marker `lagrange-green-failed` written at line 47 of `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green`), but nothing reads them on a schedule. The loop host's health pass (`coding-loop/FR-1616`, `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex`) already turns stopped automatons into alert items every two minutes; it has no check of green. See design.md, Evidence.

## What Changes

- **A green that stays behind main is an alert (`coding-loop/FR-1648`).** The health pass reads, for each loop repository whose mirror holds a `green` ref, the committer time of `green` and whether `main` is ahead of it. When `main` is ahead and green is older than 24 hours, it finds `green:behind:REPO`, naming the sha, its age and the count of `main` commits behind it.
- **Two failed nightly proofs in a row are an alert.** When the two newest `green-full` verdict rows of a repository in the host's verdict stream are both `red`, it finds `green:proofs:REPO`, naming both commits, their failed steps and log paths.
- Both are findings of the existing pass, so each is one alert item of `coding-loop/FR-1617`, resolved when its check passes again.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1648` (added); it adds two checks to `coding-loop/FR-1616`.

## Non-Goals

- Making the proof pass: the lane lggreen-1128 fixes the reds of 2026-11-28.
- The estate check's own green age and owner check (`deployment/FR-1584`, draft `name-a-mirror-green-with-no-owner-or-older-than-its-bound`): that check runs on a converge or a host check; this one runs every two minutes on the loop host and reaches the orchestrator as an alert. When both land, they share the age reading.
- A failed unit of the nightly service: `unit:` findings of `coding-loop/FR-1616` and the alarm of `deployment/FR-514` already cover a unit that fails; a proof that ends red with its row written is the case they miss.

## Metric

- Days a green stayed behind main longer than 24 h with no alert item: 8 (2026-11-20 to 2026-11-28). Target 0: the alert opens within one health period of the 24 h mark.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex`: two checks, two limits (`green_age_hours: 24`, `green_reds: 2`).
- A new test file `packages/lagrange_loop/test/lagrange/loop/health_pass_green_test.exs`.
