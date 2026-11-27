## Decisions

- **D1. A bulkhead per extension.** `Lagrange.Platform.Bulkhead` is a process
  under `Lagrange.Platform` that starts the extension's supervisor, with the
  default intensity of its own, and starts it again with a delay of 1 s
  doubling to 60 s when it exits. It stops with the platform. A supervisor
  that has run for five minutes resets the delay. A start that fails at boot
  stops the boot.
- **D2. Escalation stops at the bulkhead.** A supervisor that gives up exits
  to its bulkhead, which traps exits; `Lagrange.Platform` never sees it.
- **D3. The heap bound is the VM default**, set in `Lagrange.Platform.init/1`
  with `:erlang.system_flag(:max_heap_size, ...)`, `kill: true`,
  `error_logger: true`. Processes started before it are outside the bound.
- **D4. The tree's shape.** `tree/3` holds one `Bulkhead` per extension with
  children, in place of its children. Tests that read the flat list read the
  bulkhead's children through `Lagrange.Platform.Bulkhead.children/1`.

Each restart of an extension's supervisor is logged with the extension's
name and the delay.

### Enforcement

The scenarios; the tree test of `platform/FR-086/S1`, which now names the
extension supervisors.

### Reuse record

| Candidate | Verdict |
|---|---|
| `Supervisor` with `max_restarts` | reused inside the bulkhead; alone it escalates |
| `:temporary` extension supervisors | rejected: a lost extension would stay lost until a deploy |
| `gatehouse/capped.ex` | rejected: it bounds one function's heap in tooling, not a tree |
| `spawn_opt` on each child | rejected: the platform does not write an extension's start functions |

## Risks / Trade-offs

- A wrongly sized bound ends a working process. 2 GiB is the first value;
  the log names the process and the config key moves it.
- A crashing extension restarts for ever at one minute, and its log line is
  the sign. Nothing alerts on it here.
