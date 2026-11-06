## Why

`keep-repository-text-in-english` forbids Cyrillic in the repository's
text and in commit messages. Its `text` step matches all five Cyrillic
blocks, but the commit-msg helper matches U+0400-U+04FF only (its design,
D3: "lead byte D0-D3"). A message holding a letter from Cyrillic
Supplement (U+0500-U+052F), Extended-A (U+2DE0-U+2DFF), Extended-B
(U+A640-U+A69F) or Extended-C (U+1C80-U+1C8F) passes the hook, though the
same letter in a file fails the step. The two checks keep two copies of
one rule, and the copies have already drifted.

## What Changes

- `Gatehouse.Text` holds the one list of Cyrillic ranges; the step's
  regex is built from it.
- `Gatehouse.Text` generates the helper's UTF-8 byte pattern from the
  same list; the helper holds that pattern between marker lines.
- A test checks that the helper's pattern equals the generated one, and
  runs every code point of each range, and its neighbours, through both
  checks.

## Non-Goals

- No change to which files the step reads, the allowlist, or the switch.
- No change to `.githooks/commit-msg`: it already calls the helper.
- No per-script setting: the rule stays Cyrillic only.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1053`.

## Impact

- `gatehouse`: `Gatehouse.Text` (the range list, the regex built from
  it, the byte pattern generator), `priv/githooks/commit-msg-text` (the
  generated pattern between markers), and the new
  `test/gatehouse/cyrillic_class_test.exs`.

## Consumers

- Every checkout that sets `text: [cyrillic: :forbid]`: a message in any
  Cyrillic script is refused the same way a file is.
