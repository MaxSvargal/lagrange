## ADDED Requirements

### Requirement: `verification/FR-1081` - a relative link in an agent-read doc resolves to a file

With `docs: [links:]` in `.gatehouse.exs`, every relative markdown link
(`[text](target)`, `![alt](target)` and a reference definition
`[ref]: target`) in a file the globs match SHALL name a path the
repository lists, as a tracked or untracked but not ignored file, or a
directory holding one. The target is read relative to the doc's own
directory, without its `#anchor` and `?query`, and percent-decoded. A
finding names the doc, the line and the target. The check SHALL skip a
target with a scheme (`http:`, `https:`, `mailto:`), a link inside a
fenced code block or an inline code span, and a link in an HTML comment.
A glob that matches no file is a finding of the dead-path check.

#### Scenario: a link to a missing file fails {#verification/FR-1081/S1}
- **GIVEN** a fixture repository whose `docs/agents/a.md` links `../METHODOLOGY.md`, which no listing holds, and `b.md` in the same directory, which exists
- **WHEN** the `doc_links` check reads the repository
- **THEN** it reports one finding, `docs/agents/a.md` at the line of the first link, naming `../METHODOLOGY.md`, and none for `b.md`

#### Scenario: text that is not a relative link is skipped {#verification/FR-1081/S2}
- **GIVEN** a doc with an `https:` link, a `mailto:` link, a link inside a fenced block, a link inside an inline code span and a link inside an HTML comment, each to a path that does not exist
- **WHEN** the check reads it
- **THEN** it reports nothing

#### Scenario: a directory resolves and an ignored file does not {#verification/FR-1081/S3}
- **GIVEN** a doc linking `../../packages/x` (a directory holding a tracked file) and `../../_build/log.md` (a file the repository ignores)
- **WHEN** the check reads it
- **THEN** it reports the ignored file and not the directory

### Requirement: `verification/FR-1082` - an anchor names a heading of its target

A link with an `#anchor` to a markdown file, or `#anchor` alone for the
doc itself, SHALL name a heading of that file, by the slug GitHub gives
it: lower-cased, punctuation other than hyphens and underscores dropped,
spaces turned into hyphens, a repeated slug suffixed `-1`, `-2`, in the
order of the headings. Headings inside a fenced code block do not count.
An anchor into a file that is not markdown is not read.

#### Scenario: an anchor with no heading fails {#verification/FR-1082/S1}
- **GIVEN** `skills.md` linking `methodology.md#when-it-is-stuck`, and `methodology.md` existing with no heading of that slug
- **WHEN** the check reads the repository
- **THEN** it reports the link with the anchor named, and the same link passes once the heading `## When it is stuck` exists

#### Scenario: slugs follow the rules of the host {#verification/FR-1082/S2}
- **GIVEN** a target with the headings `## A, B: c_d`, `## Same`, `## Same` and, inside a fenced block, `## Hidden`
- **WHEN** links to `#a-b-c_d`, `#same`, `#same-1`, `#same-2` and `#hidden` are read
- **THEN** only `#same-2` and `#hidden` are reported

#### Scenario: an in-page anchor and a non-markdown target {#verification/FR-1082/S3}
- **GIVEN** a doc linking `#missing` and `#present` (a heading of its own) and `lib/a.ex#L10`, which exists
- **WHEN** the check reads it
- **THEN** it reports `#missing` only

### Requirement: `verification/FR-1083` - the gate reads the changed docs, and every doc when a target may be gone

The `doc_links` step SHALL fail its gate on any finding of FR-1081 or
FR-1082. In `precommit` it SHALL read the changed docs the globs match,
and every doc when a changed path no longer exists; with no such path it
SHALL skip. In `prepush`, in `--all` runs and in `openspec.check` it SHALL
read every doc. Its fix names the finding's file and line.

#### Scenario: only a changed doc is read {#verification/FR-1083/S1}
- **GIVEN** a diff that changes one doc under `docs/agents/` and no deleted path, while another unchanged doc holds a broken link
- **WHEN** `Ops.DiffScope` plans the step
- **THEN** it runs on the changed doc alone and does not report the other doc

#### Scenario: a deleted target runs the step whole {#verification/FR-1083/S2}
- **GIVEN** a diff that deletes `packages/x/usage-rules.md`, which an unchanged doc links
- **WHEN** `Ops.DiffScope` plans the step
- **THEN** it runs on every doc and reports the unchanged doc's link

#### Scenario: a clean tree passes whole {#verification/FR-1083/S3}
- **GIVEN** this repository at the commit that lands the change
- **WHEN** `mix gatehouse.step doc_links --all` runs
- **THEN** it exits 0 with no finding, and `mix prepush` lists the step
