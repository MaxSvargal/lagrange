## Why

The owner decided on 2026-11-08 that one green `mix prepush` proof on the exact tree is enough to push `main`, whether it ran on the person's machine or on a loop host. The pre-push hook still reads only the local record (`mix gatehouse.passed`, `testing/FR-940`), so a pass proven on the server forces a second local run of about 40 minutes for the same tree.

## What Changes

- **`mix gatehouse.passed.import <gate> <commit> --from <ssh-target>:<checkout-path>`.** It reads the remote `<checkout-path>/_build/<gate>.passed` over `ssh`, finds the row for the commit, and accepts it only when the row's tree equals the local tree of the commit and the local tree is clean at that commit. It then appends the row to the local record with a fourth column, `from:<ssh-target>`.
- **It refuses with a reason** on no row for the commit, a tree mismatch, a dirty local tree, or an ssh failure, and writes nothing.
- **The hook's refusal names the import** as the alternative to a local `mix prepush`.
- **Old rows keep working.** The reader matches on the first two columns, so three-column rows and four-column rows both pass.

## Non-Goals

- Trusting a host's word without the tree check. A row for another tree is refused.
- Signing, notes or any transport but `ssh cat`; `accept-a-reference-host-prepush-pass-in-the-push-hook` owns that design.
- Naming a product or a host in gatehouse: the target is an argument.
- Changing what `mix prepush` records or what the hook runs.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1111`.

## Impact

- `packages/gatehouse`: new `Gatehouse.PassImport` and `mix gatehouse.passed.import`; `Gatehouse.Gates.clean_head/1` becomes `@doc false` public; the refusal text of `mix gatehouse.passed`.
- `docs/agents/gates.md`: one line on pushing `main`.

## Consumers

- `mix gatehouse.passed.import`, called by a person or an orchestrator before a push of `main`; the pre-push hook's message points at it.
  Cost: one ssh read per import.
  Escape hatch: run `mix prepush` locally, or `git push --no-verify` as today.

## Assumptions

- The checkout on the host and the local one hold the same commit, so a shared commit sha with a different tree can only mean a damaged ledger, and is refused.
- The owner's decision of 2026-11-08 covers a pass recorded by `mix prepush` on a loop host for the same tree; no further trust check is made on the host.
