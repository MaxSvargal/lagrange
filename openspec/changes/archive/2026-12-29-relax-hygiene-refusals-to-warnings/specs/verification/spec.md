## MODIFIED Requirements

### Requirement: `verification/FR-1208` - an overlong subject is folded into the body

When a commit subject is longer than 72 characters and holds a space at or
before column 68, the message repair SHALL cut the subject at the last such
space, end it with " ...", and insert a first body line of "..." followed by
the rest of the subject, then a blank line, above the body as typed. Words
SHALL not change. A subject with no such space, and a merge, revert or
autosquash subject, SHALL be left as typed.

#### Scenario: an 85-character subject {#verification/FR-1208/S1}
- **GIVEN** a message whose subject is 85 characters of words and whose body has one paragraph
- **WHEN** the repair runs
- **THEN** the subject is at most 72 characters ending " ...", the first body line starts with "..." and holds the rest, a blank line follows, then the paragraph as typed, and the commit-msg check passes

#### Scenario: one long token {#verification/FR-1208/S2}
- **GIVEN** a subject that is one 90-character token
- **WHEN** the repair runs
- **THEN** the message is unchanged and the check warns of its length (`gates/FR-1994`)

#### Scenario: a merge subject {#verification/FR-1208/S3}
- **GIVEN** a subject `Merge branch '...'` of 80 characters
- **WHEN** the repair runs
- **THEN** it is unchanged

