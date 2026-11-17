## Why

`openspec/specs/deployment/spec.md` holds 164138 bytes in 99 requirements
(measured with `wc -c` on `server/main` 223de52c0, 2026-11-17), over the
160000 of `spec_cap:` in `.gatehouse.exs`, read at `packages/gatehouse_openspec/lib/gatehouse/open_spec/spec_bytes.ex:3` (`verification/FR-071`), so
`mix gatehouse.openspec.bytes` reports it and every OpenSpec step re-reads
it. Open changes add 128 more `deployment` requirements. The capability
holds one subject by its Purpose (how a production install is built,
migrated and hardened) and two that grew beside it: the hardening and
backup rules of a host, and the loop host that the coding loop runs on.
The owner decided on 2026-11-05 that a spec over the cap is split by
subject and the cap is not raised (`split-the-testing-capability`, Why).
`split-the-coding-loop-and-verification-specs` splits the other two specs
over the cap and adds the script this change uses.

## What Changes

- **Three subjects leave for new capabilities**, each requirement kept with
  its id (`deployment/FR-NNN`), text and scenarios byte for byte (the
  identity mapping of `split-the-testing-spec-by-subject` D1). Sizes are
  the bytes from a requirement's title line to the line before the next
  title, measured on 223de52c0:

| New capability | Subject | Moved now | Bytes |
|---|---|---|---|
| `host-hardening` | the host's kernel, edge, firewall, accounts, secrets, memory pressure, updates and logs | FR-006, FR-009 to FR-019 | 19454 |
| `host-backup` | the backup a deploy takes, escrow keys, restore and passphrase rules | FR-145, FR-146, FR-148, FR-149, FR-201, FR-211, FR-212 | 10289 |
| `loop-host` | the loop host: its checkouts, accounts, prepush runs, mirror hook, staging row and database limit | FR-255, FR-256, FR-259, FR-261, FR-263, FR-305, FR-306, FR-317, FR-318, FR-345, FR-346, FR-349, FR-376, FR-377, FR-379, FR-393, FR-394, FR-405, FR-407 | 29980 |

- **Seven ids wait for the open changes that modify them** (design D2, scan
  of `openspec/changes/*/specs/**` on 223de52c0) and move in a one-id
  follow-up when that change archives (task 4.2):

| Capability they join | Ids | Open change that modifies them |
|---|---|---|
| `host-backup` | `deployment/FR-147` | `harden-the-shared-host` |
| `loop-host` | `deployment/FR-253`, `FR-258`, `FR-295` | `stabilize-the-loop-and-main-gate` |
| `loop-host` | `deployment/FR-257` | `bound-the-prepush-plan-and-stop-it-at-the-first-red` |
| `loop-host` | `deployment/FR-262` | `spread-turns-over-one-loops-accounts`, `stabilize-the-loop-and-main-gate` |

- **Sizes after the move** with about 250 bytes of Purpose and header per
  new spec, the waiting ids still in place: `deployment` about 104400
  (65 percent of the cap); the new specs start at about 10500, 19700 and
  30200 bytes. After the follow-ups, `deployment` is about 85300.
- **The shared-host requirements stay**: `deployment/FR-094`, `FR-202` to
  `FR-209` and the sandbox, release-slot and rename groups are edited by
  `host-owns-the-machine` and `harden-the-shared-host`, and by 20 other
  open changes under `specs/deployment/`; moving them now would leave
  those deltas naming ids the capability no longer holds.

## Non-Goals

- Raising `spec_cap:` or adding a per-spec row.
- Renumbering, rewording or re-wrapping any requirement or scenario.
- Moving the requirements listed as waiting, or the shared-host group,
  before their open changes archive.
- Retargeting the requirements that open changes ADD to `deployment`: each
  owning lane files them under the right capability when it next merges
  `main`.
- Editing any test, tag, baseline or lock digest.

## Capabilities

### New Capabilities

- `host-hardening`, `host-backup`, `loop-host`: the subjects of the table.

### Modified Capabilities

- `deployment`: requirements leave with their ids.

## Impact

- `openspec/specs/deployment/spec.md` and three new
  `openspec/specs/<capability>/spec.md` files (at archive).
- The one-sentence list of capabilities in
  `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/lanes.md`.
- No product code and no script of its own: it uses the two scripts of
  `split-the-coding-loop-and-verification-specs`.
