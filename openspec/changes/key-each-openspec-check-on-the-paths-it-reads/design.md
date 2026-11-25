## Context

`Mix.Tasks.Openspec.Check` (`ops/lib/mix/tasks/openspec.check.ex:27`) gives each step a content key from its `paths:` (`testing/FR-1186`) and passes a step whose key holds a recorded pass.

## Evidence

MEASURED 2026-11-25 on 130.17.17.61, read only, the `budget:` lines of `train*-check.log` in `/home/dev2/orch` (28 logs hold a figure, train11 has none). The order is the train order, so the values are the run's own wall clock at load 30 to 100 on 130:

111.0, 117.2, 118.7, 126.6, 129.7, 130.6, 146.0, 155.0, 159.9, 162.9, 163.4, 165.6, 176.0, 177.3, 183.7, 184.3, 189.8, 189.8, 194.9, 203.4, 210.2, 219.9, 237.3, 256.1, 259.2, 265.4, 344.7, 348.3 s. Median 180.5 s.

Prepush runs on the check host, same step: 70.4 (train5), 31.8 (train6a, step total), 67.5 (train7e), 109.2 (train12b), 123.0 (train13), 181.5 (train31), 54.0 (train33x). The 30 s of `gates/FR-028` was measured on the developer Mac on 2026-11-17.

Train33's steps (`train33-1125-check.log`): `openspec.status.check` 118.5, `scenario links` 102.5, `ash sync` 87.2, `lessons` 75.5, `change files` 68.8, `change shape` 54.9, `citations` 19.7, `cited ids` 14.0, `spec refs` 16.1, `openspec validate` 16.1, `gates.check` 11.9. The rest are under 12 s. The sum of all steps is about 640 s, two at once; the run took 344.7.

## Decisions

### D1. What a step reads

The `paths:` of a check are the globs it reads on the base: `lessons` reads `openspec/lessons.tsv`, the changes' contracts and the mix tasks; `ash sync` reads `packages/*/lib/**` and the domains' sidecars; `openspec.status.check` reads `openspec/changes/**`. Where a check reads the whole tree by git (`scenario links` reads the tests of every package), its `paths:` are `**`, with the reason written in `whole:`.

### D2. The key holds what the check reads outside files

The `actor` option of a check is in its key today (`ops/lib/mix/tasks/openspec.check.ex:112`). `--all` ignores the key.

### D3. Findings of a step that is passed earlier

A step that is passed earlier has no finding and its line says `passed earlier`. A step whose `paths:` omit a file it reads would pass a red: D1's lists are tested by a step table test that fails when a check's own `check:` module reads a path outside `paths:` in a fixture run.

## Risks / Trade-offs

- [A `paths:` list that misses an input passes a red] -> the `whole:` reason and the table test; `--all` at the prepush runs every step.
- [A key store that grows] -> `Gatehouse.StepKey.store/1` prunes as today.
