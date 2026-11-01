## Context

See proposal.md, Why. `Gatehouse.Graph.References` decides the tier in a `cond` (`references.ex:226-236`): `@moduledoc false` is internal, a `tier:` tag wins, a text moduledoc is `:public`, otherwise `:undocumented`. `tier.ex` counts `:public` and `:extension` as published. An earlier draft of the connection change said an untagged module already counts as internal, and that was wrong. Full reference counts are in `refs-by-module.txt` from the audit, and task 1.1 regenerates them, because that file is not in the repository.

## Goals / Non-Goals

**Goals:** the snapshot, the tier check and a person all agree on what is public.

**Non-Goals:** reshaping big public roots. `Lagrange.Engine` stays, and tags decide what it promises.

## Decisions

### D1. Tag first, facade next, flip last

The order is fixed. Tag every module a product names and that should be public. Build the facade and move callers. Then flip the `cond` so a text moduledoc means internal. Flipping first would turn 375 Axonn names into debt on the same day, and many of them would be names that deserve to be public. Rejected: a codemod tagging everything `:public`, since that restates today's accident.

### D2. The flip is one breaking event

`Gatehouse.Api.problems` demands a `### Breaking` entry per dropped row. The flip drops about 1,000 modules, so one entry with a package-level glob is accepted for this commit only, through a dated exemption in the changelog check. Rejected: one line per row, which nobody reads.

### D3. The facade

```elixir
Lagrange.Engine.Port.AgentRuns.start_run(thread, text, opts) # {:ok, %RunView{}} | {:error, %Refused{}}
Lagrange.Engine.Port.AgentRuns.signal(run, :name, payload, opts) # :ok | {:error, %Refused{}}
```

`%Refused{reason: atom, detail: term}` is a Splode error of class `:invalid`, matching Ash's errors. It lives only on the facade, so no other package changes. Task 1.2 reads whether `AgentRuns.start_run/3` and `Engine.start_run` differ in being sync or async, which is unverified. If they differ, the facade takes `async:` and the old difference becomes one option. Reads that Axonn uses from `Pipeline` and `Pipelines` get tagged where they stand.

### D4. The ceiling resets once

Each product's `internal-framework-references.ceiling` is rewritten to the measured count in the upgrader's commit, with its reason, and then only falls. The end date for that debt comes from `give-every-ratchet-an-owner-and-an-end`.

### D5. Enforcement

| Rule | Mechanism |
|---|---|
| Untagged is internal | The `cond` in `References`, plus `FR-088/S1` |
| Surface is listed | `--surface` reading the same tier function, so it cannot drift |
| One way to start a run | Other starters tagged internal, counted by `testing/FR-293` |

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Gatehouse.Graph.References` and `tier.ex` | Extended. |
| `api.snapshot` and `Gatehouse.PackageSurface` | Adopted for the listing. A new manifest is rejected. |
| `LagrangeTestKit.surface/0` | Adopted as the model of a stated surface. |
| `testing/FR-293` | Adopted as the ceiling. A second count is rejected. |
| `Lagrange.Product.Upgrade` `rename/2` | Adopted for call-site rewrites. |
| Ash Splode | Adopted for `%Refused{}`. |

## Risks / Trade-offs

- [A published module loses its tag by accident] → Task 2.2 diffs the surface against every name both products use, and the canary shows the rest.
- [The facade adds a layer over `AgentRuns`] → It is one module that replaces two public entries, and the old ones stop being promises.
- [The glob exemption hides a real break] → It expires by date and names this change.

## Migration Plan

1. Tag in place, with no behaviour change. 2. Land the facade and the upgrader. 3. Move both products' pins. 4. Flip the default and reset ceilings in one Lagrange commit, then in each product's upgrade.

Rollback before step 4 is a revert. After step 4, a revert restores the old default, and tags stay harmless.

## Open Questions

- Are `AgentRuns.start_run/3` and `Engine.start_run` sync or async? Task 1.2 answers. D3 holds both outcomes.
