## 1. Before the archive

- [x] 1.1 Run `perl check/back-translate.pl specs/agents/spec.md ../../specs/agents/spec.md` and `perl check/back-translate.pl specs/assets/spec.md ../../specs/assets/spec.md` from this change's directory; each modified requirement reports `back-translation identical=yes` and `no Cyrillic=yes`. Verify `agents/FR-489/S1` and `S2` still pass in lagrange_engine (`test/lagrange/deliverables_test.exs`). Oracle: a gloss that changes a letter of a name, or a dropped scenario, reports `NO`. {tier: standard}
  Fault-injection: packages/lagrange_engine/lib/lagrange/deliverables/naming.ex -- a clash is suffixed after the extension
  Caught-by: packages/lagrange_engine/test/lagrange/deliverables_test.exs -- "the second of two equal names is suffixed before its extension"

## 2. In the archive commit

- [ ] 2.1 {person: person/001-archive-the-change-then-apply-ed.md} Archive the change, then apply `ed -s openspec/changes/archive/2026-10-29-declare-deliverables-with-spark/specs/agents/spec.md < patches/archived-agents-spec.ed` (path of this change after its own archive), and run `check/back-translate.pl` on the result against `git show HEAD:<that file>`: identical. Oracle: `git diff --stat` on the archived record shows two lines changed.
- [ ] 2.2 {person: person/002-in-the-same-commit-remove-from.md} In the same commit, remove from `text: [allow:]` in `.gatehouse.exs` the two entries design D3 quotes (`openspec/specs/{agents,assets}/spec.md` and the archived agents record); `mix gatehouse.step text` passes. Oracle: removing them before 2.1 fails the step on the archived record's Cyrillic.
- [ ] 2.3 {person: person/003-in-the-same-commit-tick-keep.md} In the same commit, tick `keep-repository-text-in-english` task 4.1.

## 3. Gates

- [ ] 3.1 Run `openspec validate translate-the-agents-and-assets-specs --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `mix precommit`.
