## 1. The text step

- [x] 1.1 Add `Gatehouse.Text`, the `text:` key and `Gatehouse.Steps.step(:text)`, wire it into `ops/lib/gates.ex`; verify `verification/FR-1040/S1`, `S2`, `verification/FR-1042/S1`, `S2` and `verification/FR-1043/S1`; oracle: matching `\p{Cyrillic}` names a combining accent in S1.
  Fault-injection: packages/gatehouse/lib/gatehouse/text.ex -- returned `[]` instead of `[n]` for a Cyrillic line in cyrillic_lines/2
  Caught-by: packages/gatehouse/test/gatehouse/text_test.exs -- "a Cyrillic line outside the allowlist is named by file and line"
  Fault-injection: packages/gatehouse/lib/gatehouse/text.ex -- dropped the `not` in the stale-entry filter of scan/2
  Caught-by: packages/gatehouse/test/gatehouse/text_test.exs -- "an entry that covers no Cyrillic any more is named for removal"
  Fault-injection: packages/gatehouse/lib/gatehouse/text.ex -- replaced the block ranges with `\p{Cyrillic}`
  Caught-by: packages/gatehouse/test/gatehouse/text_test.exs -- "a Cyrillic line outside the allowlist is named by file and line"

## 2. The commit-msg hook

- [x] 2.1 Add `packages/gatehouse/priv/githooks/commit-msg-text`, refusing a Cyrillic message under `cyrillic: :forbid`; verify `verification/FR-1041/S1`, `S2` and `verification/FR-1043/S2`; oracle: a byte range of D0-D1 only passes S2's letters at the top of the block.
  Fault-injection: packages/gatehouse/priv/githooks/commit-msg-text -- narrowed the lead-byte class from `[\320-\323]` to `[\320-\321]`
  Caught-by: packages/gatehouse/test/gatehouse/commit_msg_text_test.exs -- "a Cyrillic body line is refused and an English message passes"
  Fault-injection: packages/gatehouse/priv/githooks/commit-msg-text -- replaced the `cyrillic: :forbid` test with `true`
  Caught-by: packages/gatehouse/test/gatehouse/commit_msg_text_test.exs -- "with the rule off a Cyrillic message passes"
- [ ] 2.2 {person: person/001-commit-msg.patch} A person applies `person/001-commit-msg.patch` to `.githooks/commit-msg` (`git apply openspec/changes/keep-repository-text-in-english/person/001-commit-msg.patch`): it counts the subject in characters and calls the helper.
  Deferred: `.githooks/` is protected from agents in this workspace; the patch is checked with `git apply --check`.

## 3. Clean the tree

- [x] 3.1 Move the kernel, billing and hosting mail text to Gettext with English msgids and `ru` catalogues, and read `Locale.label/1` from the catalogue (design D7); verify each package's mail tests in both languages.
  Behavior-preserving: every mail renders byte for byte as before in `en`, `ru` and with no locale.
- [x] 3.2 Write non-Latin test input as `\u{...}` escapes, translate the incidental fixture, the `doc_rules.ex` example and the `read-a-products-openspec-dialect` scenario (design, "Decisions per file").
  Behavior-preserving: the same strings reach the code under test.
- [x] 3.3 Set `text: [cyrillic: :forbid, allow: [...]]` in `.gatehouse.exs` with the four temporary entries, and run `mix gatehouse.step text` over the whole tree: passed.
  Behavior-preserving: configuration only.

## 4. Left for a person

- [ ] 4.1 {person: person/002-translate-the-cyrillic-examples-in-openspec.md} Translate the Cyrillic examples in `openspec/specs/agents/spec.md` (the deliverable naming scenario: name the non-Latin product in prose, or write it as escapes) and `openspec/specs/assets/spec.md` (the download scenarios naming non-Latin file names), through an SCR or a change delta, with the archived copy in `openspec/changes/archive/2026-10-29-declare-deliverables-with-spark/specs/agents/spec.md`; then drop their two `text: [allow:]` entries.
  Deferred: `openspec/specs/**` is read-only to agents.
  Carried by `translate-the-agents-and-assets-specs` (owner, 2026-11-05: one change translates the two specs and the archived copy with zero change in meaning). That change's archive commit applies its MODIFIED deltas, rewrites the archived copy and drops the two entries; tick this task in that commit (its task 2.3).
  SCR-001 (`scr/001-two-specs-hold-cyrillic-examples.md`) is answered by the same change: its proposed replacement (escapes, archived copy follows, the two entries go) is what that change does, with an English gloss after each escape.
- [ ] 4.2 {person: person/003-a-person-adds-gatehouse-exs-to.md} A person adds `".gatehouse.exs"` to `readonly:` in `.gatehouse.exs`, so only a person changes `text: [allow:]` (design D5).
  Deferred: an agent's own diff edits `.gatehouse.exs`, so the `readonly` step would refuse it.

## 5. Gates

- [x] 5.1 Run `mix precommit`, `openspec validate keep-repository-text-in-english --strict`, `mix gatehouse.openspec.ids`, `mix gatehouse.step layers`, `mix gatehouse.step text` and `mix gates.check`.
  Behavior-preserving: gates only; all passed on 2026-11-05 (`gatehouse.openspec.ids`: 0 collisions).
