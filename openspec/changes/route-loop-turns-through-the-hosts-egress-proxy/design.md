## Context

A loop turn runs `sudo -n lagrange-as USER ... claude -p --setting-sources
project` (`coding-loop/FR-007`, `coding-loop/FR-240`). `lagrange-as` resets the
environment and runs `mise exec`, which applies the `[env]` of the config
`MISE_GLOBAL_CONFIG_FILE` names (`lagrange_mise_config`). So the mise config
is the one place every turn's environment is set on a host, and the hotfix of
2026-12-06 used it. `model-access/FR-030`'s "egress proxy" is the platform's
fetch-confining proxy for product stages and is not this.

## Evidence

- `/etc/lagrange-loop/mise.toml.before-proxy-1206` (backup) against `/etc/lagrange-loop/mise.toml`: three lines added to `[env]`, `HTTPS_PROXY`, `HTTP_PROXY` = `http://127.0.0.1:7897`, `NO_PROXY = localhost,127.0.0.1,::1`; turns resumed after it (orchestrator's report, 2026-12-06 ~15:20Z).
- `packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:265`: an error `result` with no earlier clause is `{:ok, turn}`, so before this change the runner graded a blocked turn as one that moved no line (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3657`).
- `git clone` of a mirror whose `objects/` holds a directory the user cannot open fails; `--no-local` clones it: `packages/lagrange_host/test/loop_host_steward_checkout_test.exs`, "each steward clone task's flags ...".

## Goals / Non-Goals

Goals: the proxy is inventory; a host that reaches no API is the machine's
failure, held and named once; a start proves egress before it spends a turn.
Non-goals: proposal.md, Non-Goals.

## Decisions

- **D1. The proxy goes into the mise config's `[env]`, not into `lagrange-as`'s `env_vars`.** Every command under the toolchain reads it, and `mise exec` is already the step that sets a turn's environment; one variable, one file. Options weighed: `lagrange-as` `env_vars` (would also reach `-n` git runs that need no proxy) or the account's settings (not read under `--setting-sources project`).
- **D2. A no-egress turn parks as a refused turn (`limit refused: ` ask), with a `harness_fault` event of cause `egress`.** The watch already retries such a run once a probe session is accepted (`coding-loop/FR-013`), which is exactly "egress is back". A `harness` park kind would be retried on load and disk (`coding-loop/FR-1946`), which say nothing about egress.
- **D3. The pause is a limit hold on every pool account for `limit_wait:`**, reason `no egress to the agent's API on <dir>`. The hold store is what `Accounts` reads before every turn; `AccountState.quota/1` skips it, so health does not report it as a spent quota.
- **D4. One notice per host, keyed `egress:<hostname>`,** opened by the runner from the turn path and from a refused start; `Inbox.open/2` keeps one open item per key.
- **D5. The probe is `curl` of the API root in the account's turn environment, after a signed-in answer.** No connection (`000`) and 403 fail; any other code passes, as an unauthenticated 401 proves the API was reached. `ANTHROPIC_BASE_URL` wins when set. Option `:egress` names the URL (`false` for none), the seam a test points at a local listener; no test reaches a real API.
- **D6. The steward's two clone tasks take `--no-local`.** It costs a pack transfer from a local mirror, seconds, once per missing checkout.

## Risks / Trade-offs

- [The other local clones of a mirror on the loop host have the same exposure: `lagrange-canary`, `lagrange-deploy`, `lagrange-deps-refresh`, `lagrange-hourly-canary`, `lagrange-rehearse`, the lane-gate seats (`tasks/lane_gate.yml:61`) and the prepush seats] -> a follow-up change gives each `--no-local` with a fixture test.
- [`curl` missing on a host] -> the probe cannot tell and passes; the turn path (`coding-loop/FR-2135`) still catches a dead turn.
- [A turn's API error words change] -> the pattern list in `Stream.no_egress/1` is the one place to extend; an unmatched error stays a turn that moved no line, as before.

## Forward review

### Related changes

- `resume-a-session-the-usage-limit-stopped` and `coding-loop/FR-013`: the refused-turn park and its probe retry, reused.

### Options

Two-way door: one inventory variable, one stream pattern list, one probe
option. Weighed in D1, D2 and D5.

### Load and time budget

One `curl` of at most 10 s per account at a change's start; one pattern
scan of a turn's ended stream.

### Complexity

O(events of a turn) for the scan; O(accounts) holds per dead turn.

### Resource bounds

One hold per account per dead turn, lifting itself after `limit_wait:`;
one open notice per host.

### Recursion and re-entry

A probe session that dies on the network holds the host again and is not
accepted; the run stays parked, never retried in a loop.

### Failure and degraded mode

No `curl`: the probe passes and the turn path still catches the dead turn.
An unmatched error text: today's behaviour.

### Security and tenancy

No credential is read or logged; the probe sends no key. The proxy URL is
inventory, never a repository default.

### Public interface

Inventory keys `lagrange_loop_egress_proxy` and `lagrange_loop_no_proxy`;
agent option `:egress`; event `harness_fault` with `cause: egress`; inbox
key `egress:<host>`. Compatible: an unset variable renders today's config.

### Observability

The notice quotes the API error or the probe's answer and the URL; the
`limit_hold` event names `no_egress` and its end.

### Second and third step

The other local mirror clones of the loop host take `--no-local` (Risks).

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/accounts.ex:237-280`,
`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:250-270`,
`packages/lagrange_host/priv/ansible/roles/toolchain/templates/mise.toml.j2:11-20`.
