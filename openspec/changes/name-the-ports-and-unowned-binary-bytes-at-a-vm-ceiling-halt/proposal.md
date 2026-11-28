## Why

Lane rsmem2 of RESHER (2026-11-27) found that the binary memory of a test VM went from 62 MB to 3546 MB inside one 20 ms sample while
processes referenced 5 MB of it: Postgrex sockets with no `:buffer` let the `tcp_inet` driver allocate about 7 MB per read, owned by no process.
The ceiling halt report ranks processes by their own memory (`lagrange@493844003:packages/gatehouse/lib/gatehouse/ceiling.ex:89-100`);
`verification/FR-1584` (`count-a-vm-ceiling-halt-as-the-trees-red`, approved, unbuilt) adds a `held binary:` line ranked by refc binaries that
`Process.info(pid, :binary)` lists. Both name processes; for rsmem2 the bytes belonged to ports, so a report with the line of FR-1584 would still show a
small share and no culprit.

The other half of the ask, the scoped-tests hook running `mix test` on the loop host 130, is already approved as `verification/FR-1577`
(`run-no-tests-from-the-edit-hook-on-an-agent-host`, specs/verification/spec.md:3): it covers an agent host skip, a load skip and the routing to the check host.
`lagrange@493844003:packages/gatehouse_openspec/priv/claude_plugin/scripts/scoped-tests.sh:40` still runs `mix test` unconditionally; that is its task, not a new draft.

## Evidence

- RESHER commit `2ca0fa3b` message (via `lagrange@493844003:openspec/changes/bound-a-test-repos-socket-buffer-in-the-kit/proposal.md` on lane/memgate-1127, not on main): binary 62 to 3546 MB in one sample, 5 MB referenced by processes, `tcp_inet` blocks of 4 to 8 MB, loopback sndbuf 7485696 bytes. Not read: the RESHER commit itself.
- 2026-11-27 20:33Z, 178: six RESHER precommits held GBs each; the halt and kill lines named no holder.

## What Changes

- **`verification/FR-1586`: the ceiling halt report ranks TCP ports by their driver buffer and names the unowned binary share.** After the `held binary:` line, the report prints `unowned binary:` with the VM's binary memory less the bytes the union of all processes' refc binaries (counted once per binary) reference, and a line `held port:` with the five TCP ports of the largest `buffer` option, each with its owner process label, the `buffer` value in KB and the peer address.

## Non-Goals

- Bounding the buffer: `bound-a-test-repos-socket-buffer-in-the-kit` (open on lane/memgate-1127) and RESHER's own config.
- The scoped-tests hook: `verification/FR-1577`.
- The ranking by refc binaries: `verification/FR-1584`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-1586` (added); it extends `verification/FR-1584`.

## Metric

- Ceiling halts of a test VM whose report names no holder of the bytes: 1 of 1 for rsmem2. Target 0, measured by S1.

## Impact

- `packages/gatehouse/lib/gatehouse/ceiling.ex` and `packages/gatehouse/test`.
