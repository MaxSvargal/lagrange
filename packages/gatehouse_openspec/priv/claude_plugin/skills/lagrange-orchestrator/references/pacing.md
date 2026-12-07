# Budget, pacing and the weekly report

## Budget and pacing

Read, do not estimate: `status` (budget, pace, holds), `metrics --weeks 2`
(per-tier first-pass rate, overflow rate, tokens per closed task), `tune`
(knobs, bounds, windows). The loop paces by the plan's weekly limit
(`:max_5x` or `:max_20x`), never a daily figure. Your levers:

- `priority CHANGE N --by orchestrator --rev R`: what starts first; over pace
  only priority 1 and 2 start.
- `tune KNOB VALUE --reason TEXT`: within bounds, after `tune --dry-run`.
- `pause`/`resume` of a loop or `--staging`; never `--budget`, `--scr`, `--rule`. (advisory: command choice of the orchestrator)
- `stop --loop RUN [--release] [--hold CHANGE]` to end one loop's unit
  without pausing the others; never stop a unit by hand. (advisory: command choice of the orchestrator)

Lane mode: the same numbers, applied yourself (`references/playbooks.md`, "Pacing lanes").

## Weekly report

Once each ISO week closes, run `mix gatehouse.metrics`, with `--repo`
for each checkout you drive. Name every `MISSED` target in the plan the
same day with the lane or the person item that answers it; no target
stays missed without one. Never edit a target by hand: `--write`
tightens targets, and loosening one takes a change
(`--raise METRIC VALUE --change NAME`).

## Vitals and the digest

The watch writes a `vitals` entry each window (`loop: [vitals: [minutes:]]`, 60 by default) and one for each gate or loop wait past its 7-day median; the brief puts the unacted one first until `vitals acted`. `digest [--json]` is the person's one read: the check-in with its cursor left in place, the last `vitals` entry, the open plan items, the approved queue, the claimed changes and the estimates to a green base and to staging, each with its source.
