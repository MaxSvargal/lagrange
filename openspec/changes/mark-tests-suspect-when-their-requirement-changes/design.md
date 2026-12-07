## Context

See proposal.md - Why. A test links to a scenario through a key
(`@tag scenario:`, `subject:`) or a header line; the lock holds a digest
per scenario. Both exist; nothing compares the commit that wrote a test
with the commit that moved its scenario.

## Best practices applied

- **Suspect links (requirements traceability).** DOORS and similar tools
  mark every link of a changed requirement suspect until someone reviews
  the linked artifact; the mark clears by an edit or a recorded review.
  This change applies that rule to scenario-to-test links.
- **Content-addressed approvals.** A confirmation is keyed by the digest it
  was given for, as an approval test or a lock row is, so it expires by
  itself when the text moves again.
- **Reuse the declarations people already write.** No new annotation: the
  links are the keys and headers the link check and the selection already
  read.
- **Fail on the diff that causes it, list the rest.** A gate that fails on
  history blocks unrelated work; only the diff that moves a scenario fails,
  and the history is a report.

## Evidence

MEASURED 2026-12-01 in the worktree at `lane/drafts-1201` (base
`c612414313`), with a read-only script over `git log --since="30 days ago"
--no-merges` of the lock: for each commit, the scenario rows whose digest
changed; for each row, the test files at the head whose `scenario:` tag or
`# protects:` line names the scenario or its requirement; then whether the
commit touched one of them, and whether the row's last move is newer than
the last commit of every linked test.

- 108 commits touched the lock; 23 moved 41 scenario rows; 27 rows had a
  linked test; 24 of those commits touched none of the row's tests.
- 26 rows moved in the window with a linked test; 6 are newer than every
  linked test at the head: `testing/FR-1035/S1` (`ccf48a8eb6`),
  `deployment/FR-093/S3` (`af0426f4f9`), `engine/FR-557/S1`
  (`0f17a15902`), `testing/FR-922/S2` (`0bbbabc401`), `platform/FR-074/S1`
  (`33b09daaf1`), `model-access/FR-046/S3` (`eb03dde315`).
- `git show af0426f4f9 -- openspec/specs/deployment/spec.md`: the WHEN and
  THEN of `deployment/FR-093/S3` changed in an archive of 36 changes;
  `packages/lagrange_host/test/host_wide_names_test.exs:9-13` already
  grades the new text, last changed in `b4def889b0` the day before. This
  is the case S2 of `verification/FR-9109` clears.
- Links in use at the head: 1144 test files carry a `scenario:` tag, 254 a
  `# protects:` line, 18 a `# guards:` line, of 2193 test files.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/scenario_links.ex:149`:
  `linking_tests/2` maps ids to `{file, line}` of linking tests.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/obligation_lock.ex:57`:
  `spec_rows/2` computes the rows of one spec body, usable for a delta.

## Decisions

### D1. The age comparison

For a scenario S and a linked test T: C is `git log -1 --format=%H -- T`.
The digests S had at C are the rows `ObligationLock.spec_rows/2` gives for
S over the living spec at C and over each open change's `specs/` at C
(`git show C:PATH`). T is suspect when the head's lock digest of S is in
none of them. A test changed in the same commit as its scenario is never
suspect.

### D2. Links

`ScenarioLinks.linking_tests/2` for keys, plus `# protects:` and
`# guards:` lines naming a scenario id, or a requirement id (which links
each of its scenarios). A `# guards: PATH` line naming a path is not a
link and is ignored here.

### D3. Where it fails

`Gatehouse.OpenSpec.Suspects` is a `Gatehouse.Check` with a `for_diff`
that runs only when the diff changes the lock; it computes D1 only for
the scenarios whose rows the diff changed, so its cost is bounded by the
diff. The whole-tree run (no `--since`) is the report task and is not a
gate.

### D4. Confirmations

`openspec/confirmed.tsv`, one row `<scenario>\t<digest>\t<reason>`,
`merge=union` in `.gitattributes`. `mix gatehouse.openspec.confirm`
writes the row with the head's digest and drops an older row of the same
scenario. The `confirmed: <id> <reason>` record is this row; a commit
trailer was rejected because a gate reads trees, not messages, and the
reason should be reviewable in the diff.

### Reuse record

- `Gatehouse.OpenSpec.ScenarioLinks.linking_tests/2`: reused.
- `Gatehouse.OpenSpec.ObligationLock.spec_rows/2` and `parse_lock/1`:
  reused.
- The header parser of `testing/FR-1434` (once it lands): shared.
- `Gatehouse.OpenSpec.Guards`: not used; it lists guard requirements, not
  test headers.

## Risks / Trade-offs

- [A confirmation becomes a rubber stamp] -> it needs a reason and is
  reviewed in the diff; it expires on the next move.
- [A rename or a move of a test file resets its age] -> `git log -1` on
  the path counts a rename as a change; a renamed test is treated as
  re-confirmed. Accepted: a rename is a touch by a person.
- [Many tests link one requirement through `# protects:`] -> each is
  named once; the count is bounded by the links already written.
- [History rows in the report are noisy] -> the report is not a gate, and
  each line names the commit to read.

## Forward review

### Related changes

`mix gatehouse.openspec.related "suspect test scenario changed lock digest protects confirm"`:
the changes named in the proposal's Overlap.

### Options

Two-way door: one check, two tasks and one ledger file; removing them
leaves the lock and links as they are.

### Load and time budget

One `git log -1` and a few `git show` per linked test of a moved scenario;
the 2026-11-19 archive moved 12 rows, so tens of git calls, under a
second each.

### Complexity

Linear in moved scenarios times linked tests times open changes at C.

### Resource bounds

Git processes only; no network.

### Recursion and re-entry

Confirming writes a row; the next run reads it; a second confirm replaces
it.

### Failure and degraded mode

A lock or spec the check cannot parse is a finding naming the file; the
check does not pass silently.

### Security and tenancy

n/a: repository text only.

### Public interface

`mix gatehouse.openspec.suspects [--since REF]`,
`mix gatehouse.openspec.confirm SCENARIO REASON`, the `confirmed:`
setting.

### Observability

One line per suspect with the moving commit; the check's findings name
both ways out.

### Second and third step

The reviewer skill reads the suspect list of a hand-back; a coder session
whose task modifies a scenario gets its suspects in the brief.
