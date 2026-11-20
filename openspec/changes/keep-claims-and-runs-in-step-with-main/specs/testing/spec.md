## ADDED Requirements

### Requirement: `testing/FR-1427` - the commit gate checks the requirement ids the changed files cite

The precommit gate SHALL include a citation step whose input key
(`gates/FR-030`) is the commit's changed files. For each requirement id
cited in backticks in a changed file it SHALL resolve the id as
`testing/FR-298` does (a living spec, an active change of this
repository, or an upstream living spec) and SHALL fail naming the file,
the line and the id of each it cannot resolve. An id held only by an open
change of an upstream repository SHALL NOT resolve. A product that names
its own citation command in `.gatehouse.exs` `openspec: [cite_check: CMD]`
SHALL have `CMD` run with the changed files as arguments in place of the
built-in step. The whole-tree ceiling of `testing/FR-298` SHALL stay as it
is.

#### Scenario: a commit citing an id only an upstream draft holds is refused {#testing/FR-1427/S1}
- **GIVEN** a product whose upstream holds `sandbox/FR-900` only in an open change, and a staged file that cites `` `sandbox/FR-900` ``
- **WHEN** the commit gate runs
- **THEN** it fails naming the file, the line and `sandbox/FR-900`

#### Scenario: unchanged files are not read {#testing/FR-1427/S2}
- **GIVEN** a tree where an unchanged file cites an unresolved id under the ceiling, and a staged file whose citations all resolve
- **WHEN** the commit gate runs
- **THEN** the citation step passes and reads only the staged file

#### Scenario: a product's own citation command runs on the changed files {#testing/FR-1427/S3}
- **GIVEN** `.gatehouse.exs` with `openspec: [cite_check: "mix docs.refs"]` and two staged files
- **WHEN** the commit gate runs
- **THEN** `mix docs.refs` runs with the two paths as arguments and its exit decides the step

### Requirement: `testing/FR-1428` - a merge that moves main outside the landing gets a citation verdict

Gatehouse SHALL ship a `post-merge` hook beside its others, and the
command `mix gatehouse.githooks.hook post-merge` that the hook runs, so a
product that keeps hooks of its own calls the same command from its
`post-merge`. When a merge or fast-forward moves the checkout's default
branch, the command SHALL return at once and, detached, run the
whole-tree citation check (the step of `testing/FR-1427` over every
tracked file, or the product's `cite_check` with no arguments) on the new
`HEAD` and record its result in `Gatehouse.Verdicts` as a `cite` verdict
for that tree, unless a verdict or a pass for that tree already stands or
the merge was made by the landing command (`GATEHOUSE_LANDING` set). A red
`cite` verdict SHALL be printed to the terminal of the next git command
that runs a gatehouse hook in that checkout, and the commit gate SHALL
refuse a commit whose parent's tree holds a red `cite` verdict unless the
commit's own tree passes the check, naming the findings and that the
merge brought them.

#### Scenario: a fast-forward with a dangling citation turns red {#testing/FR-1428/S1}
- **GIVEN** a checkout on `main` and a branch whose tree cites an id no holder holds
- **WHEN** `git merge --ff-only` of that branch runs on `main`
- **THEN** the merge succeeds, a red `cite` verdict for the new tree names the file and the id, and a following commit on top that leaves the citation is refused naming it

#### Scenario: the fix clears the refusal {#testing/FR-1428/S2}
- **GIVEN** the red verdict of S1
- **WHEN** a commit on top removes the dangling citation
- **THEN** the commit gate passes it

#### Scenario: merges that need no check {#testing/FR-1428/S3}
- **GIVEN** a checkout on `main`
- **WHEN** a merge runs with `GATEHOUSE_LANDING` set, or onto a tree with a recorded green pass, or on a branch other than `main`
- **THEN** no `cite` verdict is recorded and the hook returns at once
