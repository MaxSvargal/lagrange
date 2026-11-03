## Why

On 2026-11-03 `ex-sandbox-gateway.service` leaked one descriptor per forward. It reached 1023 of its 1024 soft limit and refused about 9,700 egress forwards with `:emfile` for 15 minutes. `mix host.probe` stayed green and nothing alerted. The limit is now `LimitNOFILE=65536` and the leak fix ships later, but nothing watches the headroom, so the next leak is found the same way.

## What Changes

- A kernel host reader, `/usr/local/bin/<product>-descriptors`, counts `/proc/<MainPID>/fd` of each active unit in `lagrange_descriptor_units` against the soft "Max open files" in `/proc/<MainPID>/limits`. It prints counts only.
- `mix host.probe` runs it after the sandbox launch probe and fails when a unit holds 80% of its soft limit or more, naming `mix host.logs <unit>`.
- The hosting extension sets `lagrange_descriptor_units: [ex-sandbox-gateway.service]` in its `roles.exs`, so only a product with hosting counts the gateway.
- The alert check's minute run records the counts first, as root, and alerts: warning at 50%, critical at 80%.

## Non-Goals

- Fixing the gateway's leak. It ships in ex_sandbox.
- Counting every process in a unit's cgroup. The gateway's MainPID is the BEAM, which holds the sockets.
- A per-unit threshold. One rule for every named unit until a second unit needs another.

## Impact

- `lagrange_host`: the `platform` role's `status.yml` and defaults, the `alerting` role's watch unit and `product-alert`, `Mix.Tasks.Host.Probe`, `LagrangeHost.Report.parse/2`.
- `lagrange_hosting`: one variable in `priv/ansible/roles/roles.exs`.
- A host gets the reader and the alert at its next converge. Until then `mix host.probe` warns that the reader did not run and does not fail.
- Capability: `deployment`.
