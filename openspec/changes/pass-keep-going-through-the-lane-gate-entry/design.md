## Context

`gates.keep_going` is declared with its env override in the settings schema. A lane run through the 178 entry cannot set it because the entry's command line is `lagrange-lane-gate REPO GATE`, with the bundle on stdin and no environment from the caller.

## Decisions

- **D1. A flag on the entry, not an env pass-through.** The caller's environment is not trusted across ssh; a flag is one audited word.
- **D2. Per run.** The flag sets the setting for one run and leaves the host's settings alone.
- **D3. The header says it.** A run header names the source of `gates.keep_going`, as `gates/FR-1579/S1` shows.

## Evidence

- `~/lanes/gatecost-1126.md` F6: "`GATEHOUSE_KEEP_GOING` cannot be passed through `lagrange-lane-gate`. Recommend a `keep-going` gate option on the entry for lane runs."
- `openspec/changes/declare-gatehouse-settings-in-one-schema/specs/gates/spec.md:48` and `:129` define the setting and its header line.

## Risks / Trade-offs

- [A kept-going run costs more time] -> it is opt-in and the verdict still fails on the first red.
