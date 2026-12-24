## Context

`Mix.Tasks.Openspec.Check` (`ops/lib/mix/tasks/openspec.check.ex:27`) gives each step a content key from its `paths:` (`testing/FR-1186`) and passes a step whose key holds a recorded pass.

## Evidence

MEASURED 2026-11-25 on 130.17.17.61, read only, the `budget:` lines of `train*-check.log` in `/home/dev2/orch` (28 logs hold a figure, train11 has none). The order is the train order, so the values are the run's own wall clock at load 30 to 100 on 130:

111.0, 117.2, 118.7, 126.6, 129.7, 130.6, 146.0, 155.0, 159.9, 162.9, 163.4, 165.6, 176.0, 177.3, 183.7, 184.3, 189.8, 189.8, 194.9, 203.4, 210.2, 219.9, 237.3, 256.1, 259.2, 265.4, 344.7, 348.3 s. Median 180.5 s.

Prepush runs on the check host, same step: 70.4 (train5), 31.8 (train6a, step total), 67.5 (train7e), 109.2 (train12b), 123.0 (train13), 181.5 (train31), 54.0 (train33x). The 30 s of `gates/FR-028` was measured on the developer Mac on 2026-11-17.

Train33's steps (`train33-1125-check.log`): `openspec.status.check` 118.5, `scenario links` 102.5, `ash sync` 87.2, `lessons` 75.5, `change files` 68.8, `change shape` 54.9, `citations` 19.7, `cited ids` 14.0, `spec refs` 16.1, `openspec validate` 16.1, `gates.check` 11.9. The rest are under 12 s. The sum of all steps is about 640 s, two at once; the run took 344.7.

MEASURED 2026-12-25 on the developer Mac (Mac15,10, 14 cores) in this worktree, `GATEHOUSE_ACTOR=runner mix openspec.check --all`, load average 11.6 at the start and 20.1 at the end, 230.3 s wall clock (408.7 s user), two steps at once. Seconds per step: openspec.status.check 81.0, change folder 16.7, inferred dependencies 10.9, ash sync 10.2, scenario links 9.8, change files 9.7, unreserved ids 7.8, change shape 7.6, gates.check 3.9, citations 3.4, grader refs 2.8, cited ids 2.7, spec refs 2.4, change path ref 2.0, openspec validate 1.8, cited ids lowered 1.2, archive index 1.0, lessons 1.0, archived scenarios promoted 0.9, docs.rules 0.9, bookkeeping.raises 0.7, raise decided 0.6, openspec.ids.check 0.6, archive binaries 0.5, obligation lock 0.4, scr status 0.4, bookkeeping.debt 0.3, evidence 0.3, person files 0.3, the other thirteen 0.1 or less. Six steps were red on the base tree that run read (consumers, metric line, scenario links, cited ids, citations, forward review): the run reports them and is not changed by them.

The reads, from the code of each check: `Tree.load` reads `openspec/changes/*/` (`.openspec.yaml`, `tasks.md`, `specs/*/spec.md`) and `openspec/specs/**`, and `Gatehouse.OpenSpec.settings/1` reads `.gatehouse.exs`; so `change shape`, `change files`, `change folder`, `metric line`, `openspec.ids.check`, `freeze`, `ticked without a contract`, `pending graders`, `inferred dependencies`, `spec bytes`, `design bytes`, `archive index`, `archive binaries`, `obligation lock`, `forward review` (plus `openspec/schemas/**`) and `openspec.status.check` (plus the chain ceilings) read nothing else. `proposed contract` adds `mix.exs` of each app, `lessons` adds the gate lists, the mix tasks of `git ls-files` and `openspec/lessons.tsv`, `ash sync` adds the sources and the config of the Ash domains, `host addresses` reads only `.gatehouse.exs`. `openspec.status.check` also asks whether the file a `{later: FILE}` marker names exists; the `--all` of the prepush covers a deleted target. The checks that read a file any setting, citation, journal row or ref names (`consumers`, `journals`, `unreserved ids`, `contract test location`, `change path ref`, `scenario links`, `spec refs`, `cited ids`, `cited ids lowered`, `archived scenarios promoted`, `grader refs`, `citations`, `evidence`, `gates.check`, `tier table`, `docs.rules`, `person files`, `scr status`, `bookkeeping.*`, `raise decided`) cannot be bounded by a glob and say `whole:`.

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
