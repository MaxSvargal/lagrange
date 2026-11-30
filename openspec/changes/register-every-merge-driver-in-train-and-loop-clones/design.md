## Context

`Gatehouse.MergeDrivers.config/1` (`packages/gatehouse/lib/gatehouse/merge_drivers.ex:30`) returns the rows for `merge.tasks`, `merge.regenerate` and `merge.record`; `register/2` (line 45) writes them into one checkout. Nothing calls it in a clone the lander or a loop host creates, so a clone has whichever drivers someone registered once.

## Decisions

- **D1. The config is the list.** Registering by the config means a new driver reaches every clone on its next fetch with no edit to a name list in the lander.
- **D2. Check before merge, not only register.** A registration that failed silently (read-only config, wrong user) is the same red as none; the check names the driver instead of leaving a conflict list to decode.
- **D3. Compare the row text.** A driver that exists with another command line counts as missing, since the driver script path moves with the checkout.

## Evidence

- Trainq events log on the lander host, 2026-11-27: `02:02Z RED train69` naming 12 `openspec/changes/*/rehearsal.txt`; the base clone's config held `merge.tasks` and the bookkeeping driver only; registered by hand at 02:10Z. The log is outside this repository.
- `.gitattributes` carries `merge=record` for `rehearsal.txt` (`openspec/changes/merge-rehearsal-records-by-the-merged-tree/proposal.md`, "The rule").
- `openspec/changes/check-a-trains-merged-tree-before-its-slow-steps/specs/landing/spec.md:38` names three drivers.

## Risks / Trade-offs

- [A clone with a local driver override] -> the check names it; the fix is the register call.
