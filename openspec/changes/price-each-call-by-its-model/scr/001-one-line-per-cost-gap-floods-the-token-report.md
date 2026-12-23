# SCR-001: One line per cost gap floods the token report

Status: proposed

Recommended: accept; `metrics --tokens` prints the gaps as one line and lists them with `--gaps`.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-2167`
Iterations affected: 0 (found while bounding the loop's output, 2026-12-24)
Cost to date on this criterion: not measured

## Current text

> `mix lagrange.loop metrics --tokens` SHALL list the week's turns with a gap and their share of all turns.

## Why the loop cannot satisfy it

It can, at the cost of the reader: on the RESHER loop on 2026-12-24 the list
was about 80 lines, one per turn, in every session that read the report. The
owner asked on 2026-12-24 to cut what the loop's commands put into a context.

## Fault layer

Spec

## Proposed replacement

> `mix lagrange.loop metrics --tokens` SHALL print the count of the week's turns with a gap, their share of all turns and the three largest, and with `--gaps` SHALL list them all.

The lane `lane/lgctx-1224` builds it as `coding-loop/FR-12245` of
`bound-what-the-loop-puts-into-a-context`.

## Behavior change?

**YES**

The full list needs a switch. `--json` is unchanged.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/coding-loop/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for `coding-loop/FR-2167`

## Alternatives considered

- Keep the list and let the 16 KB bound of the MCP server cut it: a shell and a short report still get 80 lines.

## Decision

<!-- Left empty until the person decides. `mix gatehouse.needs_person
     --accept <this file>` sets `Status: accepted` and fills the lines;
     otherwise set `Status:` to accepted, rejected or superseded and fill
     them, with `Superseded-by: <SCR path or change>` for superseded. -->

By:
Date:
Rationale:
