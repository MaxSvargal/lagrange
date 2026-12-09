## Context

See proposal.md, Why. Admission (`sandbox/FR-280`) and the workspace probe (`sandbox/FR-345`) were added by different changes; the probe hooked into the link's hello because the link is the only path to a remote gateway's workspace service.

## Decisions

- **D1. Admission awaits the hello, it does not run a second probe.** `Links.open/1` takes an optional caller to tell `{:probe, :ok | {:error, step, reason}}`; `pass/1` opens the link, waits up to the probe's timeout plus the link's connect timeout, and only then marks the gateway available. The asynchronous path for a reconnecting link stays as it is.
- **D2. The row is created first and stays unavailable on refusal.** As today, so the operator sees the gateway and its reason in the console; only the `available` flag waits for the probe.

## Risks / Trade-offs

- [`register/1` now blocks up to about 70 s] -> it is an operator action, run once per gateway; a false "available" costs more.

## Forward review

### Related changes

- `own-a-remote-sandboxs-workspace-files` (`sandbox/FR-345`): extended; its probe's verdict becomes admission's.
- `keep-a-sandboxs-workspace-on-its-gateway`: its gateway-local workspace is what the probe checks; base `b6ce661c28` dropped the NFS path, so no mode comparison is added.

### Options

Two-way door: reverting `pass/1` restores the asynchronous probe.

### Load and time budget

One probe per admission, as today; the caller waits for it.

### Complexity

One message from the link to the admitting caller.

### Resource bounds

None new: the probe's workspace is removed either way (`sandbox/FR-345`).

### Recursion and re-entry

None: the link calls back the admitting process once; a reconnect runs the probe asynchronously as before.

### Failure and degraded mode

A probe failure or timeout leaves the gateway unavailable with `probe_failed` and returns the step. Placement keeps using the other gateways.

### Security and tenancy

None new: no tenant workspace is touched; the probe uses its own workspace.

### Public interface

`Admission.register/1` and `admit/1` gain the refusal `{:workspace_probe_failed, step, reason}`; compatible for callers matching `{:error, _}`.

### Observability

The refusal is logged and returned, and the gateway row's reason shows it in the console.

### Second and third step

A console action that re-runs admission for an unavailable gateway after its converge is fixed.
