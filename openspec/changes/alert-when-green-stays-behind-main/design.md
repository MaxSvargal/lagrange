## Context

The nightly whole proof (`deployment/FR-295`) runs `lagrange-green` once a night per repository; on a pass it moves `refs/heads/green` of the mirror to the proved `main`, on a failure it leaves green and writes the marker `lagrange-green-failed` (lines 66 to 80 of `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green`). The proof unit writes one `green-full` row per run into the host's verdict stream (`deployment/FR-359`). The health pass (`coding-loop/FR-1616`) runs every two minutes as the steward and turns findings into alert items (`coding-loop/FR-1617`); its checks are listed in `findings/1` of `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex` and its limits in `@limits` there.

## Evidence

- `/var/lib/lagrange/verdicts/stream.jsonl` on 130, read 2026-11-28 as dev1: the `green-full` verdict rows of repo `lagrange`, ended at 2026-11-20T01:07Z (`b335cd8f8`, exit 1), 11-22T01:38Z (`a2bfefe28`, 1), 11-24T00:34Z (`c75688f9c`, 1), 11-24T05:41Z (`91b86aa63`, 124), 11-25T03:12Z (`61469e52a`, 124), 11-26T03:06Z (`c1299a8dc`, 124), 11-27T01:27Z (`b7682d883`, 1), 11-28T02:33Z (`fac4cf82e`, 1): eight rows, all `red`. Host state, outside this repository.
- `git log -1 d0d9980c1` in `/srv/git/lagrange.git`: committed 2026-11-20 22:56 +0700; `git rev-list --count d0d9980c1..main` printed 1442 on 2026-11-28 at main `7f171e103`.
- `/srv/git/lagrange.git/lagrange-green-failed` on 2026-11-28: `fac4cf82e...` and `/home/dev1/loops/logs/prepush-fac4cf82.log`; the log ends `the suite failed in: tier-integration_docker-host-site_cohost, tier-integration_docker-host-other, tier-topology_container-host`.
- No alert, inbox item or lane named the stale green between 2026-11-20 and 2026-11-28; the lane lggreen-1128 was started by the orchestrator on 2026-11-28 after reading the ref by hand.
- `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex`: `findings/1` calls the steward, units, ticks and asks checks only; nothing reads a mirror ref or a `green-full` row.

## Goals / Non-Goals

Goals: the orchestrator sees a stale green within one health period of 24 h, and two red proofs in a row on the morning of the second. Non-goals: the proposal's.

## Decisions

- **D1. Two checks, both in the health pass.** The pass already runs on the loop host where the mirror and the stream live, as the steward, which reads both; a new timer or unit would be a second automaton to watch.
- **D2. Age only when main is ahead, by committer time.** A green equal to `main` is fresh at any age (an idle repository must not alert). Committer time, because a rebased or merged commit keeps an old author time.
- **D3. 24 hours and 2 reds.** The proof runs once a night; 24 h past green's commit with main ahead means at least one night did not move it, and two reds in a row means the cause did not go away by itself (a load red that a rerun fixes is one row).
- **D4. Reds read by row order of the stream, per repository.** The newest two `verdict` rows of gate `green-full` for the repository; a `green` row between them ends the streak. A stream that cannot be read is `health:unread:verdicts`, as the units check names an unread scope.

## Risks / Trade-offs

- [A repository whose proof is off on purpose] -> no `green` ref means no age check, and no `green-full` rows means no streak; nothing alerts.
- [Exit 124 rows (the proof's 180-minute bound) count as red] -> intended: three of the eight rows of the evidence were 124 and each held green back.
