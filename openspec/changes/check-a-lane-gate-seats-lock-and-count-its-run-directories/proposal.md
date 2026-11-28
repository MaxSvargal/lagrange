## Why

`admit-only-ready-worktrees` (`coding-loop/FR-691`, `FR-692`, finished by lane `lgready-1128`, on main at e54eca443) checks a worktree's lock and build before a gate (`Lagrange.Loop.Ready`) and removes the `/tmp/gl-*` run directories a gate leaves. Its lane report (`~/lanes/lgready-1128.md`, "Risks as draft texts" D3 and D5) names two places on the check host that the change does not reach. Both are the lane gate's seat on the check host, so they share one change.

- **D3, readiness off the submitting host.** `Gate.check/4` skips `Ready.check/2` for a run with `:host` (`lagrange@e54eca443:packages/lagrange_loop/lib/lagrange/loop/gate.ex:160-161`), so a routed precommit is checked on the loop host only, never on the seat that runs it. The seat's prepare runs `deps.get` and the gate in one line (`lagrange@e54eca443:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1200`), so a lock mismatch on the seat is found by the gate as a red. Log `65a9ed42-precommit-c8134a4.log` shows `route: check-178 refused the run (exit 1); running here` after the seat's own lock mismatch (reported by lgready-1128).
- **D5, FR-692 on the check host is unmeasured.** The count of `/tmp/gl-*` directories on 178 cannot be read: a lane's only command there is the lane gate entry. On 130 the count was 45 (target under 50); on the check host, where most gates now run, nobody knows.

Open drafts and approved changes checked first: `admit-trains-and-lane-worktrees-by-their-lock` (approved, `coding-loop/FR-832`, `FR-833`) checks lane and train worktrees on the submitting host, not a seat clone. `heal-a-lane-gate-seat-whose-build-diverges` (draft, `deployment/FR-1517` to `FR-1519`) finds a seat whose build diverges from the other seats after a red and prints `seat-health`; it does not check the lock before a run nor count run directories. `wait-for-a-lane-gate-seat-instead-of-refusing` (draft) changes the busy answer, not the first line. None covers D3 or D5.

## What Changes

- **`deployment/FR-1619`: a seat checks its checkout's lock before it takes the run.** After the seat checks the bundled commit out, the lane gate compares `mix.lock` with the lock the seat's `deps` were fetched for. On a mismatch it fetches once (`deps.get` through the host's Hex fallback); a failed fetch ends the run with exit 75 and `lane-gate: seat N of REPO is not ready: LINE`, before any gate step, so the client reads it as environment and the route may try another seat.
- **`deployment/FR-1620`: the lane gate prints its run directory count.** The first line `lane-gate: seat N of REPO runs tree TREE ...` gains `; /tmp/gl-*: N, oldest H h`, read from the host's temp directory with no recursion.

## Non-Goals

- Healing a seat's broken build (`heal-a-lane-gate-seat-whose-build-diverges`).
- Sweeping run directories on the check host; FR-692's sweep stays where it is.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-1619` and `FR-1620`, beside `coding-loop/FR-691` and `coding-loop/FR-692`.

## Consumers

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`: every lane gate run of every repository on a check host.
  Cost: one `git hash-object mix.lock` and a compare per run; a `deps.get` only on a mismatch; one temp directory listing per run.
  Escape hatch: a seat whose lock stamp is missing fetches as today; the count line is text only and changes no exit.
- `packages/lagrange_loop/lib/lagrange/loop/gate.ex`: the routed loop gate reading the seat's answer.
  Cost: a `not ready` exit 75 is a seat refusal, so the route's FR-824 retry and fallback apply as to any refusal.
  Escape hatch: `GATEHOUSE_LOCAL_ONLY=1` keeps the gate local.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Seat runs red on a lock mismatch of the seat's own checkout | 1 known (65a9ed42), not counted | 0; each is `not ready` with exit 75 |
| `/tmp/gl-*` count on the check host | unreadable | printed on every run, under 50 |

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` (a host file: it takes effect after a converge of the check host).
