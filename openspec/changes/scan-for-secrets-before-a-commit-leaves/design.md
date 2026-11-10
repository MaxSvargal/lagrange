## Context

The gate has five `guards: :security` steps (`deps.audit`, `sobelow` and others), but none of them looks for credentials. The engine's `Recording.Secrets` holds a deny-list of seven patterns for recordings, and it lives in `lagrange_engine`, which `gatehouse` cannot depend on (`package_surface`). `mise.toml` already pins external binaries the build uses (`sops`, `age`, `uv`).

## Goals / Non-Goals

**Goals:** a credential is stopped before a commit leaves the machine, in Lagrange and in every product on the preset.

**Non-Goals:** see proposal.md.

## Decisions

### D1. gitleaks, pinned through mise

gitleaks ships as one static binary, with a maintained default rule set, entropy checks, `--redact` and allowlists. mise installs it from its registry. The version pinned is the release current when task 1.1 runs, and it is upgraded like any other tool in `mise.toml`.

Alternatives rejected: a Lagrange-written scanner, because the engine's seven patterns would need upkeep the gitleaks rules already get; trufflehog, which is larger and verifies keys against live services, so a scan would make network calls.

### D2. What each place scans

| Place | Scans | Gitleaks call |
|---|---|---|
| `secrets` step (precommit) | changed files that still exist, `Gatehouse.ChangedFiles` | `gitleaks dir` over a temporary directory holding those files at their relative paths, so allowlist paths match |
| `mix gatehouse.secrets --range` (pre-push) | the commits of the range | `gitleaks git --log-opts=<range>` |

Both pass `--redact --no-banner --report-format json --report-path <tmp>`. The step reads the JSON report and prints `file:line rule` only, so the value never reaches stdout, the catch ledger (which keeps 500 characters of a failure) or an event.

`Gatehouse.Planner.Diff` gets a `secrets` row: it runs on the changed files that still exist, and a changed `.gitleaks.toml` runs it over the whole tracked tree.

### D3. Absent tool: skip at precommit, refuse at push

Precommit runs in fresh products and in lanes, where `testing/FR-1185` requires a first green run. A file on disk harms nobody until it leaves the machine, so precommit ends `{:skipped, "gitleaks not installed: mise install gitleaks"}`, and the brief and ledger show it. The push is where content leaves, so the hook refuses there. `--no-verify` stays the person's bypass, as for every hook.

### D4. Allowlist reasons are checked by the step

Before it scans, the step reads `.gitleaks.toml` line by line, since `gatehouse` has no TOML dependency and the check needs only the `[[allowlists]]` table headers and their `description` keys, and fails on a table without a non-empty `description`. This is the same rule `testing/FR-1132` applies to preset skips: every exception carries its reason.

### D5. Enforcement

- `verification/FR-1182/S1` to `S5` in `gatehouse`'s suite; `verification/FR-1183/S1` to `S3` in `ops`' suite beside `ops/test/pre_push_hook_test.exs`, using a bare fixture remote.
- The step is `guards: :security`, which keeps it off every demotion report, including the yield report change.

### Reuse record

| Candidate | Use |
|---|---|
| `Gatehouse.ChangedFiles` | Adopted for the precommit file list. |
| `Gatehouse.Planner.Diff` | Extended with one row. |
| `mise.toml` tool pinning (`deployment/FR-004`) | Adopted for gitleaks. |
| `.githooks/pre-push` | Extended; the claim-ref early exit stays first. |
| `Lagrange.Engine.Executor.Recording.Secrets` | Not reused: wrong package, and narrower than gitleaks' rules. Fake keys in its tests go into the allowlist. |
| GitLab secret detection in CI | Not adopted: it runs after the push, which is too late for the dev-server mirrors. |

## Risks / Trade-offs

- [False positives on test fixtures (`sk-ant-` in loop and storage tests)] → task 3 runs the full tree first and allowlists each fixture with a reason before the step joins precommit.
- [A real key already sits in history] → task 3 scans history once and reports to the owner. Rotating keys and rewriting history are the owner's decisions.
- [Hook time] → a range scan of a few commits takes well under a second; task 3 records the figure.

## Migration Plan

Land the allowlist (task 3) before the step joins the gate lists (task 1.2), so no lane goes red on existing fixtures. Rollback: remove the step from `ops/lib/gates.ex` and the preset, and the hook line.
