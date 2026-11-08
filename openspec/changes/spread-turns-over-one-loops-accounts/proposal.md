## Why

The loop host runs one loop per Unix account, each with its own checkout, database, rootless Docker, prepush seats and green prover, because a Claude subscription was tied to the account that signed in. Two loops of one product on one machine race for the same changes and prove the same main twice, and the crutches that keep them apart (the cross-account green lock, the cross-account verdict skip, per-account `repos:` and `watch:`) cost a proof slot and a converge each. The owner decided on 2026-11-08: one loop per product, one checkout, and the Claude accounts serve only as model access, used in parallel by every product's loop on the host.

## What Changes

- **One loop owner per host.** `lagrange_loop_accounts` holds exactly one row, the Unix account that owns every product's checkout, loop, database, rootless Docker, prepush seats and green proof. Its row loses `repos:` (it works in every `lagrange_loop_repos` row) and `watch:`, which moves to the product's row. **BREAKING** for a declaration with two rows; the converge refuses it, naming the rewrite.
- **A host-wide pool of Claude accounts.** New `lagrange_loop_claude_accounts` rows (`name`, optional `dir`, optional `turns`). The converge creates each account's configuration directory under the owner, never reads it, and writes the pool into the host profile as `accounts:`. A person signs each account in once with `CLAUDE_CONFIG_DIR=<dir> claude /login`.
- **Turns spread over the pool.** Every coder and reviewer turn of every product loop on the host runs on the account with the fewest running turns among those not held and below their `turns:`. A limit refusal holds that account only; the other accounts keep running. A resumed session stays on the account that holds it.
- **Several orchestrators, one loop.** The product's loop is the only dispatcher of its approved changes. People and agent sessions, local or on the server, drive it through its command surface. A lane outside the loop takes a change only by claiming it on the shared mirror, and the loop starts no change another holder claims.
- **One green prover.** The cross-account `lagrange-green.lock` and the cross-account verdict skip are removed; one oneshot service and the `green` compare-and-swap serialize the proof. The busy-seat retry stays; the proof loop itself (supersede) belongs to `lane/green-coalesce`.
- **Migration.** The converge stops and disables the loop, green and Docker user units of every former loop account, and keeps their `~/loops`, `~/prepush` and databases, naming them.

## Non-Goals

- Running a turn as another Unix account (`deployment/FR-076`): an account here is a configuration directory, not a uid.
- Deleting a former account's checkouts, prepush seats, database or login.
- Sharing the test pass store between seats; `deployment/FR-263` does that, one store per product repository per host.
- Renaming `lagrange_loop_accounts`.

## Capabilities

### New Capabilities

### Modified Capabilities

- `coding-loop`: turns spread over a host-wide pool of accounts (`coding-loop/FR-240`); several orchestrators share one product loop (`coding-loop/FR-241`); a limit holds one account of the pool (`coding-loop/FR-013`); the host profile gains `accounts` (`coding-loop/FR-140`).
- `deployment`: one loop owner and the Claude account directories (`deployment/FR-264`); the converge retires the former loop accounts' units (`deployment/FR-265`); the declaration (`deployment/FR-247`), the clones (`deployment/FR-250`), the rootless engine (`deployment/FR-252`) and the green proof (`deployment/FR-262`) follow the one owner.

## Impact

- `packages/lagrange_loop`: `Lagrange.Loop.Accounts` (new), `HostProfile`, `TurnSlots`, `LimitHold`, `Agent.Cli`, `Runner`, `Reviewer`, `PlanRun`, `Watch`, and their tests.
- `packages/lagrange_host`: `LoopRows`, `LoopProbe`, the `loop_host` role (`account.yml`, `repo.yml`, `retire.yml` new, `main.yml`, `files/lagrange-green`, `templates/host_profile.exs.j2`), molecule `loop_host` and `loop_host_adopt`, and the role tests.
- The live loop host's declaration in the host repository: one row `dev1`, the pool `dev1` (`dir: ~/.claude`) and `dev2`.
- Capabilities: `coding-loop`, `deployment`.
