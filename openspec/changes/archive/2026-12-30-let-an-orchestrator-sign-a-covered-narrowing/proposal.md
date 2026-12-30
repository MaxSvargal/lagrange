## Why

A contract that asks for more than was built, with the difference already accepted in a change request, waits for a person to sign it. The person decided the matter when the request was accepted; the second signature adds a wait and no judgement. `verification/FR-1213` reserves every narrowing for a person (`packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex:253`), so a product whose owner hands this act to the orchestrator has no way to say so.

The person's own signature does not land either: the `readonly` step replays every approval as a plain one (`packages/gatehouse_openspec/lib/gatehouse/open_spec/approve_replay.ex:129`), which refuses a narrowing, so it reports the signed `contract.yaml` as an edit. A signature takes one change a call, so a batch of them costs a commit and a gate each.

## What Changes

- **`verification/FR-1213`**: a product may set `openspec: [orchestrator_narrows: [except: NAMES]]`. The orchestrator may then sign a narrowing that an accepted SCR covers. What touches money, stock, access or security stays with the person, by what the change, its contracts and its SCR already state, and so does everything that cannot be told. Without the setting every narrowing stays the person's.
- **`verification/FR-1213`**: `--narrow` takes several changes. Each is judged alone; one refused refuses the call, and all of them are one commit.
- **`verification/FR-9156`, `verification/FR-9170`**: the `readonly` step replays a narrowing as its signer's. The commit's trailers name the signer; while the commit is made, the approval tells its hooks through `GATEHOUSE_NARROWED_BY`. The content still has to be exactly what the approval writes, and a staged approval still passes for no agent and no runner.

## Non-Goals

- An agent's or a runner's session narrowing a contract: it stays refused.
- What an SCR must cover, and who accepts one.
- Turning the setting on for any product.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: MODIFIED `verification/FR-1213`, `verification/FR-9156` and `verification/FR-9170`.

## Impact

- `gatehouse_openspec`: `packages/gatehouse_openspec/lib/gatehouse/open_spec/approve/narrowing.ex`, `packages/gatehouse_openspec/lib/gatehouse/open_spec/approve/plan.ex`, `packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex`, `packages/gatehouse_openspec/lib/gatehouse/open_spec/approve_replay.ex`, `packages/gatehouse_openspec/lib/gatehouse/open_spec/scr.ex` and `packages/gatehouse_openspec/lib/gatehouse/open_spec.ex`.
- `gatehouse`: the knob in `packages/gatehouse/lib/gatehouse/config.ex` and the fix lines in `packages/gatehouse/priv/refusal_fixes.tsv`.

## Consumers

- A product whose owner lets the orchestrator sign the narrowings that an accepted SCR covers.
  Cost: one line in `.gatehouse.exs`, and a `deep_capabilities:` or `except:` list that names what the owner keeps.
  Escape hatch: leave `orchestrator_narrows:` out, and every narrowing is the person's.

## Metric

| Item | Baseline (the rule on 2026-12-30) | Target |
|---|---|---|
| Covered narrowings outside the kept areas that wait for a person | every one | 0 |
| Signed narrowings the `readonly` step reports as an edit | every one | 0 |
