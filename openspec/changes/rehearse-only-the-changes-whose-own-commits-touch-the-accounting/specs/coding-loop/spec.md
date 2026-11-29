## ADDED Requirements

### Requirement: `coding-loop/FR-834` - prepush and landing demand a rehearsal only for the changes whose own commits touch a loop accounting file

In prepush and in the landing (`--scope all`), the `loop.rehearsal` step SHALL demand a `rehearsal.txt` of the current `packages/lagrange_loop/lib` tree only for the changes named by the commits of the range that touch a loop accounting file (`runner.ex`, `prompt.ex`, `status.ex` or a file under `agent/` in `packages/lagrange_loop/lib/lagrange/loop/`): the `Change:` trailers of those commits and the change directories those commits touch, drafts left out (`coding-loop/FR-246/S8`). A change the range names by the trailer or the directory of another commit SHALL be named only in the base note of `coding-loop/FR-390` and SHALL NOT fail the step. `Ops.LoopRehearsal.pending/2` SHALL take the same set, so `mix lagrange.land` rehearses what the step demands.

#### Scenario: a train needs a rehearsal only for the lane that changed the accounting {#coding-loop/FR-834/S1}
- **GIVEN** a range that merges lane `a`, whose commit changes `runner.ex` and names change `a`, and lanes `b` and `c`, whose commits change only their own change directories and name `b` and `c`, with no `rehearsal.txt` for any of the three
- **WHEN** the step runs at `--scope all`
- **THEN** it fails naming `rehearse a` and not `b` or `c`, and with `a` rehearsed on the tree it passes and prints one base note that names `b` and `c`

#### Scenario: the accounting commit's directory counts without a trailer {#coding-loop/FR-834/S2}
- **GIVEN** a range where one commit without a `Change:` trailer changes `status.ex` and `openspec/changes/a/tasks.md`, and another commit changes `openspec/changes/b/tasks.md`
- **WHEN** the step runs at `--scope all` with no record for either
- **THEN** it names `a` and not `b`

#### Scenario: a merge commit does not widen the set {#coding-loop/FR-834/S3}
- **GIVEN** a range of two lanes merged with `git merge --no-ff`, the first changing `runner.ex` for change `a`
- **WHEN** the step runs at `--scope all`
- **THEN** it names `a` alone, and a range whose commits touch no accounting file still passes with the note "the diff touches no loop accounting file"

#### Scenario: land rehearses the same set {#coding-loop/FR-834/S4}
- **GIVEN** the range of S1
- **WHEN** `Ops.LoopRehearsal.pending/2` lists the changes to rehearse
- **THEN** it holds `a` and not `b` or `c`
