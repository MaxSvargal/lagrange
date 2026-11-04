## Context

See proposal.md, Why. `standardize-the-product-connection` builds the entries and the upgrader, and this change moves the products. Lagrange's tree is the only thing the framework parts here edit. Axonn was at `0d11bf790` for the audit, and it stays untouched until this change is applied.

## Goals / Non-Goals

**Goals:** a reader of Reelsberry can read Axonn's connection, and Reelsberry proves the path before Axonn.

**Non-Goals:** making Axonn smaller than its product needs.

## Decisions

### D1. Reelsberry first

Reelsberry names 26 framework modules in app code against Axonn's 492, so it finds the upgrader's gaps cheaply. Axonn then runs a tested upgrader.

### D2. What moves to the platform

Rule: at least two products wrote it, or the platform's own requirement demands it. `tenancy/FR-031` demands export.

| Part | Lines today | Verdict |
|---|---|---|
| `AxonnWeb.Telemetry`, Reelsberry's copy, admin kit's | 113, 93, 65 | Moves to observability. |
| `Plugs.Health` | 68 | Moves to web kit, since Reelsberry has none and needs one. |
| `ExportController`, Reelsberry's near copy | 41, 37 | Moves to web kit. |
| `axonn_web/api/*` | 912 | Stays. No second user. |
| Run inspection tasks | 444 | Stays. No second user. |
| `ColdStart`, TLS and gateway routers | 500 | Stays, and may move to hosting when a second Hosting product exists. |

Rejected: moving all of it now. Extracting from one user invents an interface.

### D3. Departures become findings

`Wiring.findings/1` already names config imports and `lagrange.exs`, so the shape joins it. Reasons live on the product definition, not a file nobody reads. `Axonn.Builder` moves to `Axonn.Product`, and `ops/contexts.exs` to the graph's standard location or a recorded reason given its 167 lines.

### D4. Axonn's cleanup, by what each item needs

| Item | What it needs |
|---|---|
| `packages/axonn_*`, 15 dirs, 500M, 0 tracked, 5 crash dumps | Local `rm` with the user's yes. No commit. |
| `.foundry` record naming the absent `Axonn.Hosting.SandboxRecord` | Delete with a commit. |
| `ops/scripts/rename_to_lagrange.exs`, `reprefix_ids.exs` | Delete with a commit. They ran. |
| `ops/test/diff_scope_test.exs`, `axonn.context.brief`, `:axonn_owner` residue | Fix or delete with a commit. |
| `docs` copies, 19 diverged of 20 Lagrange paths | Compare, then link to Lagrange's or keep with a reason. |
| 8 ADRs identical to Lagrange's | Delete Axonn's copy. |
| `hosting/renamed_workers.ex`, `studio/renamed_workers.ex`, `design/legacy_slugs.ex` | Delete after the owner confirms no production rows use the old names. |
| `spikes/` (170 files) | Leave until `add-native-clients` is decided. |
| `reference`, `.specstory`, `tmp`, `.loop`, `docker` | Leave. `reference` is cited by 2 tests, and the rest are live or untracked. |

### D5. Spec restatements are compared, not assumed

Likely overlaps from titles only are `agents-runs`, `agents-flows`, `agents` (125), `routing` (27), `sandbox`, `sandbox-deployments` (85), `axonn-deployment` (15) and `api` (9). Exact title overlap is only 3. Task 4.4 reads them, and each requirement is kept, deleted or linked to the platform's id.

### D6. Enforcement

| Rule | Mechanism |
|---|---|
| One shape | `Wiring` findings, already in precommit |
| Platform-owned parts | `FR-094` tests, and the product copies deleted |
| Connection stays small | The connection ceiling from the connection change |

### D7. How the shape is read

The shape is `Lagrange.Product.Shape`, one added term in `Wiring.findings/1`. It stays out of `file_findings`, so `mix lagrange.upgrade` is not blocked by a departure. It reads source without compiling, because a product under upgrade may not compile, and it scans `lib/**` and `apps/*/lib/**`, so Axonn's untracked `packages/axonn_*` is not read.

Reasons live in a `departures` section of the definition, `departure(subject, reason)`, read from the same source. A subject is `:product_module`, `:contexts`, `:agent_doc`, `:repo`, or the extra child's module. Root `contexts.exs` and an inline list are both standard. An absent agent doc is no finding, since the starter has none. A child list element that is a remote call, such as `X.egress_proxy()`, is not a finding, since an atom subject could not record it.

D6's "already in precommit" is not so. Only Lagrange's `ops/lib/starter.ex` calls `findings/1`, so a product's gate does not run it, and task 3.6 verifies it by calling it. Oracle: on the checkouts it names exactly D3's Axonn departures, and only `ReelsberryWeb.Telemetry` for Reelsberry, which task 2.2 removes.

### D8. Telemetry

`Lagrange.Observability.Telemetry` has `metrics/0` and no process. The copies' pollers had nothing to measure, and the VM's numbers come from `telemetry_poller`'s default poller, so a product deletes its child. Repo metric names read the repo's own telemetry prefix, which replaces Reelsberry's `reelsberry_web.repo.query`, an event no repo emits.

A `telemetry_modules` module adds its own with `metrics/0`, because observability cannot depend on web kit. Capability tier's metrics move there, as `lagrange.web.capability_tier.*`. The test holds each metric to a declared event, checking Phoenix, the VM and the repo against `library_events/0`, since they have no `events/0`.

### D9. Health

The plug takes no option and reads `Lagrange.Resource.repo()` at call time. The body is `unavailable: repo`, naming the part and no error detail. Axonn's `x-axonn-*` headers become `x-lagrange-tracing` and `x-lagrange-last-export`. `SELECT 1` is a recorded `raw_ecto` seam.

### D10. Who may take an export

Both copies were bearer links, and the mail link is also what a forwarded address holds, so the refusal lives in the domain: `download_export(token, actor:, ip:)`, which replaces `user_id:`. Membership has no role, so `FR-094`'s owner is an address the export was mailed to, which survives a purge, or a current member through the `:export_recipients` hook. The address must be confirmed.

Signed out is redirected to sign in and back, since answering it as before would let signing out bypass the refusal. Operators are a separate resource and session, so an operators' mailbox needs a user account at that address to take a purge's archive. That is a recorded trade-off of this decision. The web kit's suite now needs Postgres through the test kit, since the oracle is the real export path.

### D11. What the base commit left for the gate

`mix precommit` could not exit 0 on this change's base, so the first line through it settles what `standardize-the-product-connection`'s commit `9df900fa` left. `Lagrange.Product.Runtime` reads through `Lagrange.Env`, so its test declares variables with `with_env/1` and runs async. The functions only the kernel calls become `@doc false`, and the snapshots and baselines are rewritten. `mix gatehouse.surface --write` records `env` rows for `platform_application.ex` and `platform_kernel.ex`, which that commit's reads cause and that change's own work may shrink.

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `mix lagrange.upgrade` and `Lagrange.Product.Upgrade` | Adopted for the whole move. |
| `Lagrange.Product.Wiring` | Extended. |
| `AxonnWeb.Telemetry`, `Plugs.Health`, `ExportController` | Moved rather than rewritten. |
| `lagrange_host` deploy | Adopted for Reelsberry. Axonn's own is `keep-one-copy-of-the-tooling`. |

## Risks / Trade-offs

- [Axonn's suite slows or breaks when the kit gives the database first] → Task 3.4 compares full suite time. A real regression stops the wave and returns to the connection change.
- [The production rename breaks a host] → Each deploy writes both names first, and the second deploy removes them.
- [Deleting a shim strands an Oban job] → Shims wait on a production check by the owner.

## Migration Plan

1. Reelsberry upgrade and first deploy with both names. 2. Move Reelsberry's `health_uri`, then the second deploy. 3. Axonn upgrade on a branch. 4. Axonn's dry run goes to the owner, then two deploys on their go-ahead. 5. Cleanup commits.

Rollback before each second deploy is the previous pin, since the host holds both names. After it, the old variables must be written back too.

## Open Questions

- Do production rows still name the old workers? The owner's check decides, and task 4.2 waits on it without blocking anything else.
