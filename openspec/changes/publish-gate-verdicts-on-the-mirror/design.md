## Context

A verdict row is one JSON line under the checkout's common git directory
(`packages/gatehouse/lib/gatehouse/verdicts.ex:4`). A lane's checkout on
130, the train's clone of dev2 and each lane gate seat on 178 are three
different git directories, so each holds its own rows. The push of a
lane (`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_push.ex:71`)
and the pre-push hook (`packages/gatehouse/priv/githooks/pre-push:32`) ask
the local one only.

## Evidence

From the lane reports and briefs of 2026-11-26 on 130.17.17.61 (dev1):

- `msgcheck-1126`: msgcheck green on 178 seat 3 and not pushed, "no local
  verdict" (lane memory of that day). `seathealth-1126` the same (the
  brief of this lane).
- The RESHER landing's GitHub pre-push needed `mix gatehouse.passed.import
  prepush SHA --from gate@178.172.172.255:/home/gate/lane-gate/resher-4`
  by hand (the brief of this lane).
- The refusal text: `packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_push.ex:83`.
- `record-one-verdict-per-tree` (approved, 0 of 6 tasks ticked) syncs
  seat rows by an explicit `mix gatehouse.verdicts.sync --from SEAT`
  (`gates/FR-050`); its hand-back calls it. No reader fetches a row on
  its own.

## Decisions

### D1 The mirror carries the rows, as git notes on trees

A note under `refs/notes/gatehouse-verdicts` on the judged tree object
holds one row per line. Every checkout already fetches the mirror, so a
reader needs one more refspec and no new host or service. A `prepush` row
carries `head` beside `tree`, so the pre-push hook can match the head it
pushes.

### D2 Concurrent writers merge, bounded

`mix gatehouse.verdicts.publish` fetches the notes ref, adds the row with
`git notes append`, and pushes with `--force-with-lease` on the fetched
commit of the notes ref. On a lost race it fetches, merges with `git
notes merge -s cat_sort_uniq` and retries, at most 5 times, then records
`verdict_publish_failed` and exits 75; the local row stays. Alternative:
one ref per tree. Rejected for the ref count (open question in the
proposal).

### D3 Only gate hosts write

The mirror's `pre-receive` accepts an update of
`refs/notes/gatehouse-verdicts` only from the accounts the fleet lists as
gate writers (the check host's `gate` account and the loop host's prepush
account); any other pusher is refused with the list. A reader accepts a
published row only when its settings fingerprint is its own
(`gates/FR-049`).

### D4 Read local first, then published

`Gatehouse.Verdicts.fetch/3` returns the local row when there is one;
else it fetches the notes ref (a 10 s timeout) and returns the last
matching published row with `source: published`. A failed fetch returns
the local result and the reader prints `published verdicts not read:
REASON`.

## Risks / Trade-offs

- A notes ref grows with every gate run; a yearly prune of notes on trees
  no branch holds is out of scope and named in the open questions of a
  later change if it is needed.
- A gate host key that can push the notes ref can push nothing else: the
  `pre-receive` refuses its other refs.
