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
