## Why

A claim is a blob on the mirror (`refs/claims/<change>`), not a commit
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/id_claims.ex:70`
pushes `sha:refs/claims/ID` for a blob it wrote). On 2026-11-25 and
2026-11-26 two chat sessions fetched claims into local refs with
`refs/claims/*:refs/remotes/claims/*`, and every clone they did it in
began to fail inside git's own housekeeping. The `## Evidence` section of
the design lists what was read: 177 such refs in the loop host's clone,
two in a warm checkout, and the exact failure (`reflog expire --all`
parses every ref that has a reflog as a commit, so an automatic gc during
an accept commit printed `object X is a blob, not a commit`). No code under
`packages/*/lib` makes the fetch: the claim code only lists and fetches by
name with no destination (`packages/lagrange_loop/lib/lagrange/loop/claims.ex:23`
and `packages/gatehouse_openspec/lib/gatehouse/open_spec/id_claims.ex:98`). The
hole is a habit of people and chat sessions, and nothing in a clone says
that the refs are wrong or how to remove them. The orchestrator removed
all of them by hand on 2026-11-26.

## What Changes

- **Preflight finds the refs** (`testing/FR-1557`). `Gatehouse.Preflight`
  gets a `refs` check. It names every ref under `refs/heads/` or
  `refs/remotes/`, and every ref under `refs/claims/` or `refs/ids/`, that
  points at a blob or a tree, and gives the command that removes them.
  The check reads refs only and changes nothing.
- **Claims are inspected, never fetched into a local ref**
  (`coding-loop/FR-939`). Code under `packages/lagrange_loop` and
  `packages/gatehouse_openspec`, and the agent skills and docs they ship,
  read a claim with `git ls-remote` and `git cat-file -p SHA` (the blob is
  fetched by `fetch REMOTE SHA` with no destination, which stores no ref)
  and never write a refspec whose source is `refs/claims/` or `refs/ids/`
  and whose destination is a ref.

## Non-Goals

- Deleting refs on its own. The check prints the command; a person or the
  orchestrator runs it.
- Rewriting how a claim is stored or listed (`coding-loop/FR-241`).
- Stopping a person's own `git fetch` by hand; the preflight is the net.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1557`, the preflight `refs` check.
- `coding-loop`: adds `coding-loop/FR-939`, the no-fetch rule.

## Impact

`packages/gatehouse`: `Gatehouse.Preflight` (a sixth check beside `deps`,
`npm`, `browser`, `database` and `disk`). `packages/lagrange_loop` and
`packages/gatehouse_openspec`: a source rule over their `lib` and the
shipped skills. `docs/agents/` holds one rule line.

## Consumers

- `packages/gatehouse/lib/gatehouse/preflight.ex`: every gate run in a lane or
  loop checkout reads the refs once before it starts.
  - Cost: one `git for-each-ref` per run, under 50 ms for 10 000 refs.
  - Escape hatch: `preflight: [refs: false]` in `.gatehouse.exs`
    skips the check for a product, and the line names the setting.
- RESHER (`packages/lagrange_loop` through its `mix.exs` pin): its loop hosts
  and lanes stop failing in gc on a hand-fetched claim.
  - Cost: none beyond the check above.
  - Escape hatch: the same setting.
