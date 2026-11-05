## ADDED Requirements

### Requirement: `verification/FR-1053` - the text step and the commit-msg hook share one Cyrillic class

`Gatehouse.Text` SHALL hold the one list of Cyrillic code point ranges:
the blocks Cyrillic, Cyrillic Supplement, Cyrillic Extended-A, B and C
(U+0400-U+052F, U+2DE0-U+2DFF, U+A640-U+A69F, U+1C80-U+1C8F). The `text`
step's matcher (`verification/FR-1040`) SHALL be built from that list.
The commit-msg helper `packages/gatehouse/priv/githooks/commit-msg-text`
(`verification/FR-1041`) SHALL match the same ranges by their UTF-8
bytes, through one byte pattern that `Gatehouse.Text` generates from the
list and that the helper holds between two marker lines. A test SHALL
fail when the helper's pattern differs from the generated one, and SHALL
give the step's matcher and the helper every code point of each range
and the code point on either side of it, failing on any verdict on
which the two differ.

#### Scenario: every Cyrillic block is refused in a message {#verification/FR-1053/S1}
- **GIVEN** `text: [cyrillic: :forbid]`
- **WHEN** four commit messages each hold, on body line 3, one letter from U+0500-U+052F, U+1C80-U+1C8F, U+2DE0-U+2DFF or U+A640-U+A69F, written in the test as `\u{...}` escapes
- **THEN** the helper refuses each one naming line 3, as the `text` step names a file holding the same letter

#### Scenario: the step and the hook agree on every code point {#verification/FR-1053/S2}
- **GIVEN** each range of `Gatehouse.Text`'s list, and the code point just below and just above it
- **WHEN** each code point is passed to the step's matcher and, as a one-line message, to the helper
- **THEN** both refuse every code point inside a range, both accept U+03FF, U+0530, U+1C7F, U+1C90, U+2DDF, U+2E00, U+A63F and U+A6A0, and the test fails when the helper's lead byte class is narrowed back to `[\320-\323]`

#### Scenario: the hook's pattern is the generated one {#verification/FR-1053/S3}
- **GIVEN** the helper's pattern between its marker lines
- **WHEN** the test compares it with the pattern `Gatehouse.Text` generates from its list
- **THEN** they are equal, and adding a range to the list without regenerating the helper fails the test naming the helper's file
