## Why

A green proof takes about 58 minutes and the mirror's `main` moves every 5 to 40 minutes. `lagrange-green` cancels a running proof whenever `main` becomes a descendant of the sha it proves, so every proof is cancelled before it ends and `refs/heads/green` never moves.

## What Changes

- **BREAKING** `lagrange-green` never cancels a running proof. The supersede poll, the `lagrange-prepush --cancel` call and `LAGRANGE_GREEN_SUPERSEDE_POLL` are removed.
- A proof runs to its end; a pass moves `green` to the sha it proved.
- When a proof ends, `lagrange-green` reads the mirror's `main`. If that tip is not the sha just proved and has no verdict, it proves the tip next and skips every sha between (coalesce). The check runs inside the script, because the path unit does not fire again for requests written while the service ran.
- A failed proof writes its marker and the same re-check follows, so a main that moved during it is proved without another push (`deployment/FR-262/S10`).
- The verdict skip of `deployment/FR-262/S7` stays.

## Non-Goals

- Faster proofs.
- Cancelling or limiting a person's or a lane's prepush.

## Impact

- `packages/lagrange_host`: `priv/ansible/roles/loop_host/files/lagrange-green` and `test/loop_host_prepush_test.exs`.
- Capability: `deployment`. It modifies `deployment/FR-262` and replaces the cancel scenario `S6` of `supersede-an-older-green-proof`.

## Consumers

- The prepush account's `lagrange-green.service`: `green` advances every proof, however often main moves.
  Cost: a proof of an older tip finishes after a newer tip landed, so the newest tip waits up to one proof.
  Escape hatch: none needed; `lagrange-prepush --cancel` by a person still stops a proof.
