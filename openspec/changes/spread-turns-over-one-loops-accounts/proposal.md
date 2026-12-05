## Why

The loop host runs one loop per Unix account, each with its own checkout, database, rootless Docker, prepush seats and green prover, because a Claude subscription was tied to the account that signed in. Two loops of one product on one machine race for the same changes and prove the same main twice, and the crutches that keep them apart (the cross-account green lock, the cross-account verdict skip, per-account `repos:` and `watch:`) cost a proof slot and a converge each. The owner decided on 2026-11-08: one loop per product, one checkout, and the Claude accounts serve only as model access, used in parallel by every product's loop on the host.

## What Changes

- **One loop owner per host.** `lagrange_loop_owner`, one mapping, replaces `lagrange_loop_accounts`: the Unix account that owns every product's checkout, loop, database, rootless Docker, prepush seats and green proof. It has no `repos:` (it works in every `lagrange_loop_repos` row) and no `watch:`, which moves to the product's row. **BREAKING** for every loop declaration; the converge refuses the old variable, naming the new one.
- **A host-wide pool of Claude accounts.** New `lagrange_loop_claude_accounts` rows (`name`, optional `dir`, optional `turns`). The row named after the owner with no `dir` is the owner's default sign-in and runs with `CLAUDE_CONFIG_DIR` unset; for every other row the converge creates a configuration directory under the owner, never reads it, and writes the pool into the host profile as `accounts:`. A person signs each account in once with `CLAUDE_CONFIG_DIR=<dir> claude /login`.
- **Another user's sign-in in the pool.** A row `{user: dev2}` with no `dir` is that Unix user's default sign-in, already signed in: its turns run as `dev2` through `sudo -n lagrange-as dev2` in the owner's checkouts, which the converge shares with the loop group (umask 0002, set-group-ID directories). Retiring `dev2` as a loop owner stops only its loop and green units and keeps its sign-in and engine.
- **Turns spread over the pool.** Every coder and reviewer turn of every product loop on the host runs on the account with the fewest running turns among those not held and below their `turns:`. A limit refusal holds that account only; the other accounts keep running. A resumed session stays on the account that holds it. When no account is signed in, a turn ends at once with one notice instead of waiting.
- **Several orchestrators, one loop.** The product's loop is the only dispatcher of its approved changes. People and agent sessions, local or on the server, drive it through its command surface. A lane outside the loop takes a change only by claiming it on the shared mirror (also through `mix gatehouse.lane.new --change`), and the loop starts no code or plan run for a change another holder claims. A claim whose holder is gone lapses; any claim can be dropped with `release --force`.
- **One green prover.** The cross-account `lagrange-green.lock` is removed; one oneshot service and the `green` compare-and-swap serialize the proof. The failed-marker skip and the busy-seat retry stay; the coalescing proof loop of `coalesce-green-proofs-to-the-newest-main` is kept as it is.
- **Migration.** For each account listed in `lagrange_loop_retired`, and before it writes the owner's checkouts, the converge stops new starts, waits for running proofs, prepush runs and turns, then stops the loop, green and Docker user units, failing rather than cutting work short; it keeps their `~/loops`, `~/prepush` and databases, naming them.
- **The probe reads every sign-in.** `mix host.probe --loop` asks `claude auth status` once per Claude account, with that account's directory.
- **A limit or billing refusal is a refused turn (hotfix 2026-12-02).** A turn whose result text is the usage-limit line or a billing refusal, marked an error or not, holds its account for the pool and never counts as a finished turn or task; one notice per account and refusal opens within 5 minutes (`coding-loop/FR-013/S7`).

## Evidence

Read by the orchestrator on 2026-12-02 from the RESHER loop on 130, last 24 hours: 23 task runs, 1 converged, 17 waiting, 91 failed loops. Agent runs whose output was a Claude limit or billing refusal ("can't use your Claude subscription", "hit the Claude limit") were counted as finished: the stream reader takes a limit only from a result marked an error, and its words miss the billing refusal (`lagrange@195ca9361:packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:204`, `lagrange@195ca9361:packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:215`). Not a timed measurement.

## Non-Goals

- Running a turn as another Unix account for a row with a `dir` (`deployment/FR-076`): such an account is a configuration directory of the owner; only a `user` row runs as another uid.
- Deleting a former account's checkouts, prepush seats, database or login.
- Sharing the test pass store between seats; `deployment/FR-263` does that, one store per product repository per host.

## Capabilities

### New Capabilities

### Modified Capabilities

- `coding-loop`: turns spread over a host-wide pool of accounts (`coding-loop/FR-240`); several orchestrators share one product loop (`coding-loop/FR-241`); a limit holds one account of the pool (`coding-loop/FR-013`); the host profile gains `accounts` (`coding-loop/FR-140`).
- `deployment`: one loop owner and the Claude account directories (`deployment/FR-264`); the converge retires the former loop accounts' units (`deployment/FR-265`); the declaration (`deployment/FR-247`), the clones (`deployment/FR-250`), the rootless engine (`deployment/FR-252`), the green proof (`deployment/FR-262`) and the loop probe (`deployment/FR-251`) follow the one owner.

## Impact

- `packages/lagrange_loop`: `Lagrange.Loop.Accounts` (new), `HostProfile`, `TurnSlots`, `LimitHold`, `Agent.Cli`, `Runner`, `Reviewer`, `PlanRun`, `Watch`, `Claims`, `mix lagrange.loop`, and their tests.
- `packages/gatehouse_openspec`: `IdClaims` (claim details, replacing a lapsed claim), `LaneNew` and `mix gatehouse.lane.new --change`.
- `packages/lagrange_host`: `LoopRows`, `LoopProbe`, the `loop_host` role (`account.yml`, `repo.yml`, `retire.yml` new, `main.yml`, `files/lagrange-green`, `templates/host_profile.exs.j2`), molecule `loop_host` and `loop_host_adopt`, and the role tests.
- The live loop host's declaration in the host repository: `lagrange_loop_owner: {name: dev1}`, the pool `dev1` (no `dir`) and `dev2`, `lagrange_loop_retired: [dev2]`.
- Capabilities: `coding-loop`, `deployment`.
