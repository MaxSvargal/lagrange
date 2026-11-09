## Why

A push of `main` to the dev server's mirror did not start the green proof, twice on 2026-11-10. The `post-receive` hook wrote `lagrange-green-request` through a temporary file and `mv -f`, and the user unit `lagrange-green.path` watches it with `PathChanged=`. A rename into place does not fire `PathChanged`; a write to the existing path does. The nightly `lagrange-green-full.service` wrote `lagrange-green-full-request` the same way and has the same defect.

## What Changes

- The hook writes the sha into `lagrange-green-request` in place and still records `lagrange-green-failed` when it cannot.
- `lagrange-green-full.service` writes `lagrange-green-full-request` in place.
- `docs/agents/gates.md` says how to ask for a whole proof by hand and what a marker naming the tip does to a re-run.

## Non-Goals

- Changing the reader: `lagrange-green` and the service's `ExecStart` read one sha line and are unchanged.

## Impact

- `packages/lagrange_host`: `priv/ansible/roles/loop_host/templates/post-receive.j2`, `templates/lagrange-green-full.service.j2`, `test/loop_host_green_proof_test.exs`.
- `docs/agents/gates.md`.
- Capability: `deployment`.

## Consumers

- Pushers to the mirror and the prepush accounts' path unit: a push now starts the proof.
  Cost: a pusher needs write access to the existing request file, which the hook keeps group-writable.
  Escape hatch: write the sha into the request by hand.
