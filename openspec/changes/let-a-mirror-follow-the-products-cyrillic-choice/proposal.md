## Why

Evidence: resher@8615c09ec:.gatehouse.exs and the design's `## Evidence`. `deployment/FR-604` makes every mirror refuse Cyrillic in a pushed
commit message "whatever the product's text settings". `verification/FR-1041`
lets a product choose `text: [cyrillic: :allow]` in its `.gatehouse.exs`, and
the RESHER owner chose it on 2026-12-10 (resher@24fe0d03d). The local
`commit-msg` hook honours that choice; the mirror's `pre-receive` does not.
RESHER main resher@8615c09ec was refused on the 178 mirror with "commit
2874a96f3 holds Cyrillic on message line 1 6", although
resher@8615c09ec:.gatehouse.exs holds `text: [cyrillic: :allow]`. Two
rules about the same text, one owner decision, a refusal the product cannot
lift.

## What Changes

- The mirror hook reads the choice at the pushed ref's new tip: when the
  tip's `.gatehouse.exs` holds exactly one `text: [...]` list whose first
  `cyrillic:` setting is `:allow`, the push of that ref is not judged.
  Everything else keeps the check, the file absent, `:forbid`, a commented
  or nested setting, two `text:` lists, or any file the narrow match does not
  read (fail closed).
- The tip decides, both ways. A push that adds `:allow` passes whole, the
  commit that adds it included. A push whose tip sets `:forbid` or drops the
  line is judged whole, so earlier commits of the same push are refused.
  Refs of one push are decided each by its own tip.

## Capabilities

### Modified Capabilities

- `deployment`: `FR-604` (scenarios `S7` to `S11` added).

## Impact

`packages/lagrange_host` hook `lagrange-msgcheck-pre-receive` and its test.
Delivery is a converge of the `loop_host` role on each mirror host (178).

## Consumers

- RESHER: `.gatehouse.exs` (resher@8615c09ec:.gatehouse.exs) already chooses `:allow`, and its main stops being refused on mirrors.
- Reelsberry: `.gatehouse.exs` keeps the check until the product chooses `:allow` itself.

Cost: a converge of the `loop_host` role per mirror host; a product that writes the setting in a form the narrow match
does not read is refused and rewrites the literal.

Escape hatch: remove the `text:` line from the tip's `.gatehouse.exs`, or restore the hook without `tip_allows`.

## Metric

- Pushes refused on a mirror for a Cyrillic message by a product whose tip chooses `:allow`: 1 observed
  (resher@8615c09ec, 2026-12-10). Target: 0, checked by `deployment/FR-604/S7`.
