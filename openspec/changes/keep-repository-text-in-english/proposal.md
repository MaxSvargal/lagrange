## Why

The owner decided on 2026-11-05 that Lagrange's repository text is English
only: specs, OpenSpec artifacts, docs, agent docs and skills, code comments,
`@moduledoc`/`@doc`, and commit messages. Russian belongs in the chat with
the person, not in the tree. A scan of `main` that day found 31 text files
holding Cyrillic: hard-coded Russian mail in the kernel, billing and hosting
senders, Russian test fixtures, the `ru` translation catalogues, Russian
example phrases in a shipped engine prompt, and three specs.

Nothing stops new Russian text today. The commit-msg hook even misleads: a
Russian subject of 40 letters is reported as "80 characters", because it
counts bytes.

## What Changes

- **A `text` gate step.** `Gatehouse.Text`, a `Gatehouse.Check`, reads every
  text file git lists and fails on a Cyrillic letter outside an allowlist,
  naming file and line. It runs in `precommit` and `prepush` after
  `source_rules`; it reads each file once.
- **The commit-msg hook refuses Cyrillic.** A shipped helper,
  `packages/gatehouse/priv/githooks/commit-msg-text`, refuses a message with
  Cyrillic in its subject or body and names the line. Lagrange's
  `.githooks/commit-msg` calls it and counts the subject in characters (a
  person applies `person/001-commit-msg.patch`: `.githooks/` is protected from
  agents).
- **An allowlist a person owns.** `text: [allow: [{glob, reason}]]` in
  `.gatehouse.exs`. An entry needs a reason; an entry that covers no
  Cyrillic any more fails, so temporary entries leave when their change
  lands. `.gatehouse.exs` becomes read-only to an agent once a person lists it
  under `readonly:` (`verification/FR-1003`, task 4.2).
- **A switch.** `text: [cyrillic: :forbid | :allow]`, library default
  `:allow`, so RESHER and any product that writes in Russian is unaffected.
  Lagrange's `.gatehouse.exs` sets `:forbid`.
- **The tree is cleaned.** Mail text moves to Gettext with English msgids;
  test fixtures write non-Latin input as `\u{...}` escapes; docs and a spec
  delta are rewritten in English. What cannot leave yet is allowlisted,
  each entry naming the change that removes it (design.md, "Decisions per
  file").

## Non-Goals

- Moving the Russian translations out of the repository: that is
  `ship-russian-translations-as-a-locale-package`.
- Other scripts than Cyrillic. The owner's rule is about Russian; a second
  script is one more `text:` key when someone asks.
- Editing `openspec/specs/**`: read-only to agents. A person translates the
  two specs that hold Cyrillic (task 4.1).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1040` to `verification/FR-1043`.

## Impact

- `packages/gatehouse`: `Gatehouse.Text`, `Gatehouse.Steps.step(:text)`, the
  `text:` key in `Gatehouse.Config`, `priv/githooks/commit-msg-text`.
- `ops/lib/gates.ex`: the `text` step in the gate lists.
- `.gatehouse.exs`: `text: [cyrillic: :forbid, allow: [...]]`.
- `.githooks/commit-msg`: a person applies the patch.
- `packages/lagrange_kernel`, `lagrange_billing`, `lagrange_hosting`: mail
  text through Gettext backends, `priv/gettext/*.pot` and `ru` catalogues.

## Consumers

- Lagrange itself (`.gatehouse.exs`). Cost: the cleanup above. Escape
  hatch: `cyrillic: :allow`.
- RESHER, Axonn, Reelsberry: nothing changes until a product sets the key.
  Cost: none. Escape hatch: leave it unset.
