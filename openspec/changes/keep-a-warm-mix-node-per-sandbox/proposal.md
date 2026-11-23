## Why

Each mix proof step of a build turn is a fresh `sh -c` through `Lagrange.Hosting.execute_in_sandbox/3`. Each one pays the BEAM boot, the Mix start, the deps load paths and the compile check, about 2 s, eight or nine times in one `check`. `accelerate-the-build-agent` designed a warm node for this (its design D6) and left it out, because it is not contained: `execute_in_sandbox/3` has no process that outlives a step, so the node needs a lifetime, a secret, a health check and a cold fallback, and no test kit runs a real sandbox. Its task 4.1 moves here. Expected gain: about 2 s on each warm step, 8 to 10 s of a 23.6 s `check`, which the owner feels as a shorter wait on every build turn.

Each step runs through `packages/lagrange_hosting/lib/lagrange/hosting/interface.ex:520` (`execute_in_sandbox/3`).

## What Changes

- **A warm node per sandbox and build directory** (`sandbox/FR-341`). The first read-only mix step of a turn (`sandbox/FR-312`) starts `elixir --sname lagrange_warm_<env> --cookie <per-sandbox secret> -S mix run --no-start --no-halt`, and the sandbox's stop stops it.
- **The build agent's step runner sends a read-only step to it** as an RPC calling `Mix.Task.rerun(task, args)` under a captured group leader, the step's exit caught as its status. Read-only tasks (`run` probes, routes, audit, wiring) go warm. `Lagrange.Hosting.MixCommand` is not changed.
- **Cold stays cold where reruns are not safe.** `test`, `compile` and `ash.codegen` always run cold, since ExUnit does not rerun reliably in one VM and the other two change the node's own code.
- **A cold fallback.** A node that does not answer its health check within its bound, or whose code changed under it, is stopped, and the step runs cold with the same output and status a cold run gives.
- **A sandbox test kit** that runs a real sandbox, so the node's lifetime, secret and fallback are graded by tests, not only by design.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: adds `sandbox/FR-341`, the warm mix node.

## Consumers

one (incubating)

Axonn is the only product whose build agent runs proof steps in a sandbox through `Lagrange.Hosting.execute_in_sandbox/3`. Reelsberry takes `lagrange_hosting` only in tests of its gateway unit, and the split design lists its use of the package as not certain until its sandbox decision (`split-the-core-from-the-agent-studio` D7, 2027-02-05 at the latest). RESHER does not depend on Lagrange, and its "sandbox" is the database test sandbox, not a hosting sandbox. So the warm node stays in Axonn's tree and the shared package is not edited. When a second product runs proof steps in a sandbox, the node moves down to the package under ADR 0012 and this change is re-proposed with two consumers, a cost and an escape hatch.

## Impact

- Apps: Axonn's build agent only. No file of a shared package changes.
- No schema change and no change to another product. A product that runs the product-side batching of D6 keeps it.
- Risk: a step's output or exit status differs between warm and cold. The fallback and the equality tests guard it.
