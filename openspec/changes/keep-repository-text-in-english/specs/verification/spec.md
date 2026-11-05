## ADDED Requirements

### Requirement: `verification/FR-1040` - the repository's own text is English

With `text: [cyrillic: :forbid]` in `.gatehouse.exs`, the `text` gate step
SHALL refuse every text file git lists, tracked or untracked but not
ignored, that holds a Cyrillic letter (the Cyrillic, Cyrillic Supplement
and Cyrillic Extended blocks) and that no `text: [allow:]` entry covers,
naming the file and the first line that holds one. It SHALL skip a binary
file (a NUL byte in its first 8000 bytes, or not valid UTF-8) and SHALL NOT
count a combining mark as Cyrillic.

#### Scenario: a Cyrillic line is named {#verification/FR-1040/S1}
- **GIVEN** `text: [cyrillic: :forbid]` and no allowlist
- **WHEN** `docs/guide.md` holds Cyrillic on line 4 and `lib/clean.ex` holds a Latin letter with a combining accent
- **THEN** the step fails with one finding, `docs/guide.md:4`, telling the author to write it in English or move it into translation data

#### Scenario: a new file is read, a binary one is not {#verification/FR-1040/S2}
- **WHEN** an untracked, not ignored `notes/new.md` and a binary `assets/logo.bin` both hold Cyrillic
- **THEN** the step names `notes/new.md:1` and not the binary file

### Requirement: `verification/FR-1041` - a commit message is English

With `text: [cyrillic: :forbid]` in the checkout's `.gatehouse.exs`, the
commit-msg hook SHALL refuse a message whose subject or body holds a
Cyrillic letter, naming the line, and SHALL count the subject's length in
characters, not bytes. With the rule off it SHALL accept such a message.

#### Scenario: a Cyrillic subject is refused clearly {#verification/FR-1041/S1}
- **WHEN** a commit's subject is a Russian sentence
- **THEN** the hook refuses it, saying the message holds Cyrillic on line 1 and must be in English, and does not report a subject length

#### Scenario: a Cyrillic body line is refused {#verification/FR-1041/S2}
- **WHEN** the subject is English and line 4 of the body holds Cyrillic, including letters at the top of the Cyrillic block
- **THEN** the hook refuses the message naming line 4, and an all-English message with a non-Latin symbol such as the euro sign passes

### Requirement: `verification/FR-1042` - a person allowlists text with a reason

`text: [allow:]` SHALL be a list of `{glob, reason}` entries in
`.gatehouse.exs`, which is read-only to an agent (`verification/FR-1003`),
so only a person adds an entry. The step SHALL refuse an entry without a
non-blank reason, and SHALL refuse an entry that covers no file holding
Cyrillic any more, naming it for removal.

#### Scenario: an entry covers a file, a bare entry is refused {#verification/FR-1042/S1}
- **GIVEN** an entry for `priv/gettext/ru/**/*.po` naming the change that moves the files out, and an entry for `docs/**` whose reason is blank
- **WHEN** both globs match files holding Cyrillic
- **THEN** the `.po` file passes, the blank entry is a finding, and the `docs/` file is named as if no entry covered it

#### Scenario: a stale entry is named {#verification/FR-1042/S2}
- **WHEN** the only file an entry covers no longer holds Cyrillic
- **THEN** the step fails naming the entry's glob and saying a person drops it

### Requirement: `verification/FR-1043` - the language rule is a switch

The rule SHALL be off unless `.gatehouse.exs` sets `text: [cyrillic:
:forbid]`: with the key absent or `:allow`, the step and the commit-msg
hook SHALL accept Cyrillic, so a product that writes in Russian is
unaffected by upgrading gatehouse.

#### Scenario: the step is off by default {#verification/FR-1043/S1}
- **WHEN** `.gatehouse.exs` has no `text:` key, or sets `cyrillic: :allow`, and a doc holds Cyrillic
- **THEN** the step reports nothing

#### Scenario: the hook is off with the rule {#verification/FR-1043/S2}
- **WHEN** `.gatehouse.exs` sets `cyrillic: :allow` and a commit message is Russian
- **THEN** the hook accepts it
