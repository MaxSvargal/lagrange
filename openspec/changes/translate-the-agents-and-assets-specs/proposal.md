## Why

The owner decided on 2026-11-05 that Lagrange's repository text is
English only (`keep-repository-text-in-english`), and that day decided
how its last open item is done: "translate `openspec/specs/agents/spec.md`,
`openspec/specs/assets/spec.md` and the archived agents copy into English
through one change, with zero change in meaning" (owner, 2026-11-05).

Three requirements still quote non-Latin file names in Cyrillic letters:

- `agents/FR-489/S1` names a product and its deliverables in Russian.
- `assets/FR-019/S1` downloads a deliverable with a Russian name.
- `assets/FR-023/S1` downloads an asset with a Russian name.

The archived record of `agents/FR-489`
(`openspec/changes/archive/2026-10-29-declare-deliverables-with-spark/specs/agents/spec.md`)
quotes the same two lines. These three files are the only text files
still covered by `keep-repository-text-in-english`'s temporary
`text: [allow:]` entries for specs. `openspec/specs/**` changes only by
archiving a change, so the translation is a change.

## What Changes

- **The Cyrillic examples are written as escapes.** Each Cyrillic name
  becomes the `\u{XXXX}` escapes of its letters, the form the tests
  already use (`packages/lagrange_engine/test/lagrange/deliverables_test.exs`),
  followed once per line by an English gloss such as
  `(Russian "teapot", in Cyrillic)`. The scenarios keep their point: the
  name is non-ASCII, and it is the same name, letter for letter.
- **Every other word stays as it is.** Each requirement is carried whole
  in a MODIFIED block with its id, title, body and every scenario id
  unchanged (design D1).
- **The archived record is translated when this change archives**, by
  an ASCII `ed` script in `patches/`, because no delta can target an
  archived change (design D2).
- **The two allowlist entries leave** in the archive commit, through a
  person's edit of `.gatehouse.exs` (tasks 2.2).

## Non-Goals

- Changing what any requirement or scenario promises.
- Other specs: no other file under `openspec/specs/` holds Cyrillic.
- Editing `.gatehouse.exs`: a person removes the entries.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `agents`: modifies `agents/FR-489` (text of S1 only).
- `assets`: modifies `assets/FR-019` (text of S1 only) and
  `assets/FR-023` (text of S1 only).

## Impact

- `openspec/specs/agents/spec.md` and `openspec/specs/assets/spec.md`,
  at archive.
- The archived record of `declare-deliverables-with-spark`, at archive.
- `.gatehouse.exs`: two `text: [allow:]` entries removed by a person.
- No code. The app lagrange_engine keeps grading `agents/FR-489/S1` and
  `S2` with its existing test; the app lagrange_web_kit keeps its
  download tests, which already write the names as escapes.
- Closes `keep-repository-text-in-english` task 4.1 and carries out that change's SCR-001 (two living specs hold Cyrillic examples).

## Consumers

- None: products read neither spec. Cost: none. Escape hatch: none
  needed.
