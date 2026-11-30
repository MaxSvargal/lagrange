## ADDED Requirements

### Requirement: `verification/FR-1415` - the missing merge line of a bookkeeping file is written by its check's fix

`mix gatehouse.bookkeeping --write` SHALL append to `.gitattributes`, after the last `merge=bookkeeping` line, the `merge=bookkeeping` line of each tracked file that a `kinds:` glob selects and whose merge attribute is not `bookkeeping`, and SHALL change nothing when none is missing. The fix of the `bookkeeping.attributes` step SHALL be that command.

#### Scenario: the two lines of two new files are written {#verification/FR-1415/S1}
- **GIVEN** a repository whose `kinds:` globs select two tracked files with no `merge=bookkeeping` line
- **WHEN** `mix gatehouse.bookkeeping --write` runs
- **THEN** `.gitattributes` holds a line for each after the last `merge=bookkeeping` line, `git check-attr merge` reads `bookkeeping` for both, and a second run changes nothing

### Requirement: `verification/FR-1416` - a tracked ratchet file without an entry gets one from the same command

`mix gatehouse.bookkeeping --write` SHALL append an entry `{[path], owner: <change>, ratchet: :down}` to `bookkeeping: [ratchets:]` of `.gatehouse.exs` for each tracked ratchet file that no entry names, with the owner the `Change:` trailer of the commit that added the file. When that commit has no `Change:` trailer, or the `ratchets:` value is not a literal list, it SHALL change nothing in `.gatehouse.exs` and print the line to add.

#### Scenario: the entry is written with the change's name {#verification/FR-1416/S1}
- **GIVEN** a repository whose commit with `Change: x` added `a.lock`, and no `ratchets:` entry naming it
- **WHEN** the command runs
- **THEN** `.gatehouse.exs` holds an entry for `a.lock` with owner `x`, `bookkeeping.debt` reports nothing for the file, and a second run changes nothing

#### Scenario: no trailer, no guess {#verification/FR-1416/S2}
- **GIVEN** the same file added by a commit without a `Change:` trailer
- **WHEN** the command runs
- **THEN** `.gatehouse.exs` is unchanged and the output holds the line to add, with an empty owner to fill
