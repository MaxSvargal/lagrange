## Context

`halt/2` prints the memory classes and `largest/0` (`lagrange@493844003:packages/gatehouse/lib/gatehouse/ceiling.ex:67-100`). The halt runs when the VM is over its ceiling, so the code must stay cheap: a bounded walk of ports and processes, no allocation of its own beyond lists.

## Decisions

- **D1. Ports, not only processes.** Port buffers of the `tcp_inet` driver are not in `Process.info(pid, :binary)`.
- **D2. Unowned = total binary less the union of referenced binaries.** Counting each binary id once avoids the sum overcount FR-1584's sum can show when processes share a binary.
- **D3. The buffer option, not the byte count in flight.** `:inet.getopts(port, [:buffer])` is what the owner can change; a port in flight is a sample.
- **D4. Skipped on error.** A port that closes during the walk is dropped; the report never raises in the halt path.

## Evidence

- `lagrange@493844003:packages/gatehouse/lib/gatehouse/ceiling.ex:89`: the ranking this adds to.
- `lagrange@493844003:openspec/changes/count-a-vm-ceiling-halt-as-the-trees-red/specs/verification/spec.md:3-13`: FR-1584 and its S1.
- `lagrange@493844003:packages/gatehouse_openspec/priv/claude_plugin/scripts/scoped-tests.sh:40`: the hook line FR-1577 will guard.

## Risks / Trade-offs

- [`:inet.getopts` on a busy port blocks the halt] -> a call timeout of 200 ms per port and at most 200 ports walked.
