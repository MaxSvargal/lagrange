## Why

On 2026-12-06 from 12:00Z to 15:05Z every coder turn of both loops on host
178 (lagrange and resher, accounts dev1bel and dev2bel) died on its first API
call: "API Error: Request blocked before it reached Anthropic's API (HTTP
403) ... the network this request came from isn't allowed". From 178 a
direct request to the API answers 403; through the host's local proxy
`http://127.0.0.1:7897` (unit `mihomo-vetin`) it answers 401, the API
reached. The accounts' own `~/.claude/settings.json` holds the proxy
variables, but the loop starts the CLI with `--setting-sources project`
(`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:376`) and
`lagrange-as` resets the environment
(`packages/lagrange_host/priv/ansible/roles/toolchain/templates/lagrange-as.j2:70`),
so no turn saw the proxy. The loop read each dead turn as "stalled - the
turn moved no line" (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3657`)
and charged its retries to the change: six hours of no output and no alert.
The orchestrator's hotfix put three proxy lines by hand into `[env]` of
`/etc/lagrange-loop/mise.toml`; this change makes that the host inventory's.

The same day the steward's clone ("A missing checkout is cloned from the
mirror, as the steward",
`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/steward_checkout.yml:31`)
failed with "error opening directory
'/srv/git/lagrange.git/objects/tmp_objdir-incoming-*': Permission denied": a
local clone walks the mirror's `objects/`, where a push of another account
left its quarantine directory, mode 0700.

## What Changes

- **`deployment/FR-2206`: the loop host's egress proxy is the inventory variable `lagrange_loop_egress_proxy`, which the toolchain role writes into the mise config's `[env]`; unset means no proxy line.**
- **`coding-loop/FR-2106`: a turn whose stream ends in an API error before any tool call because the machine reached no API is a harness fault; the run parks uncharged, every account of the pool is held and the orchestrator gets one notice per host.**
- **`coding-loop/FR-2107`: the start's sign-in check also requests the API with `curl` in the turn's environment; no account reaching it refuses the start, with the same one notice.**
- **`deployment/FR-2207`: the steward's clones from a mirror run `git clone --no-local`.**

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: coding-loop/FR-2106, coding-loop/FR-2107 (added).
- `loop-host`: deployment/FR-2206, deployment/FR-2207 (added).

## Non-Goals

- The platform's own egress proxy for a stage's `WebFetch` (`model-access/FR-030`): it confines product stages, not the loop host's way out.
- Reading the accounts' own `settings.json`: the loop keeps `--setting-sources project` (`coding-loop/FR-007`); the host's environment is the one source.
- The other local clones of a mirror on the loop host (canary, deploy, deps refresh, rehearsal, lane-gate and prepush seats); named in design.md, Risks.

## Metric

- Now: 6 h of dead turns on 178 with no alert, each charged to its change. Target: the first dead turn holds the host and opens one notice; a start on a host with no egress spends no coder turn.

## Impact

- `packages/lagrange_host/priv/ansible/roles/toolchain/templates/mise.toml.j2`, `roles/toolchain/defaults/main.yml`: the proxy lines.
- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/steward_checkout.yml`: `--no-local`.
- `packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex`, `agent/cli.ex`, `accounts.ex`, `limit_hold.ex`, `account_state.ex`, `preflight.ex`, `runner.ex`: the classification, the hold, the probe and the notice.
- Tests: `packages/lagrange_loop/test/lagrange/loop/no_egress_test.exs`, `packages/lagrange_host/test/toolchain_egress_proxy_test.exs`, `packages/lagrange_host/test/loop_host_steward_checkout_test.exs`.
