# Prove a moved main by what moved

## Why
A product landing proves its merged tree for two to three hours. When `main` moves meanwhile, `packages/gatehouse/lib/gatehouse/hotfix_land.ex:219` started every proof again. On 31.12.2026 the steward's landing of RESHER had proved tree 5ad953f9 at 05:40; `main` gained a merge commit with the same files, the merged tree stayed 5ad953f9, and the landing compiled, regenerated and judged it a second time, still running at 08:10.

## What Changes
- A moved `main` whose merge gives the tree already proved goes straight to the push.
- A moved `main` that shares no file with the batch and changes no root file costs the merge, the build, the guards and the OpenSpec check, not format, Ash sections and static.

## Non-Goals
- The first proof of a batch stays as it is.

## Capabilities
### Modified Capabilities
- `landing`: what `landing/FR-009` proves again after `main` moved.

## Impact
`Gatehouse.HotfixLand`; no setting, no new command.

## Consumers
- RESHER, Axonn and Reelsberry land through it. Cost: none, the pin raise brings it. Escape hatch: `mix gatehouse.static` by hand after a landing.

## Metric
| metric | now | target | where read |
|---|---|---|---|
| landing_hours | 4.7 h for the batch of 31.12.2026 03:28, unfinished | under 3 h with one move of main | `last-landing-REPO.log` |
