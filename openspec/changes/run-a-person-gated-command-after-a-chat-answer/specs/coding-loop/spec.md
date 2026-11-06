## ADDED Requirements

### Requirement: `coding-loop/FR-195` - the orchestrator runs a person-gated command itself, by permission or after an answer

The orchestrator skill SHALL state, in `SKILL.md` and in
`references/person-gated.md`, that the orchestrator (the main chat
session, never a subagent and never a loop session with
`GATEHOUSE_ACTOR` `agent` or `runner`) runs a person-gated command
itself, in one of two ways: autonomously, when a standing permission the
person recorded (`verification/FR-1140`) covers it; or after the person
answers `Yes, run it` to an `AskUserQuestion` that holds that exact
command and its `cmd:` digest (`verification/FR-1139`). The skill SHALL
state that the orchestrator never ends a turn by handing the person a
script or command to paste; that when a guard it does not own still
refuses an answered command, it runs that command in the person's
terminal tab, which is the person's own shell, only after that
per-command answer; that each run is a row of the run ledger and, when it
commits, carries `Approved-By: person` for an answer or `Approved-By:
orchestrator` for a permission; and that a use of a standing permission
is also written to the decision log the session keeps. The skill's
"Never" list SHALL exclude `accept`, `reject`, `seen`, `resume --scr`,
`resume --budget`, `resume --rule`, `run --spend-reserve` and `scr
revert` only for a run under one of these two ways. The skill SHALL print
the digest recipe, and the recipe SHALL equal the hook's digest.

#### Scenario: the skill states both ways and the ban {#coding-loop/FR-195/S1}
- **GIVEN** the skill's `SKILL.md` and `references/person-gated.md`
- **WHEN** the plugin test reads them
- **THEN** together they hold the words "standing permission", "Yes, run it", "never ends a turn", "terminal tab" and "Approved-By: orchestrator", `SKILL.md` has fewer than 300 lines, and no file holds a Cyrillic letter

#### Scenario: the printed recipe is the hook's digest {#coding-loop/FR-195/S2}
- **GIVEN** the digest recipe in `references/person-gated.md` and a fixture command
- **WHEN** the plugin test runs the recipe and the hook's refusal for that command
- **THEN** the digest the recipe prints is the digest in the hook's message

#### Scenario: the fallback needs the per-command answer {#coding-loop/FR-195/S3}
- **GIVEN** the sentence in the skill that sends an answered command to the terminal tab
- **WHEN** the plugin test reads it
- **THEN** it names the answer as a condition and names a subagent and a loop session as never using the tab

#### Scenario: the "Never" list keeps the person's own acts {#coding-loop/FR-195/S4}
- **GIVEN** the skill's "Never" list
- **WHEN** the plugin test reads it
- **THEN** it still forbids a push or production deploy unless the operator asks for that act in the same message, and it lists the eight loop commands only with the exception of this requirement
