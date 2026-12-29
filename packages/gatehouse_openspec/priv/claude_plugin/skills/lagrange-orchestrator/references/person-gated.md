# Person-gated commands

A person-gated command is one the project lists under
`openspec: [person_gated:]` in `.gatehouse.exs`: the plugin's hook refuses it
until the person has granted it (`verification/FR-1139`). You, the main chat
session, run it yourself in one of the two ways below. The orchestrator
never ends a turn by handing the person a script or a command to paste. A
subagent never runs one, with or without a grant, nor does a loop session
(`GATEHOUSE_ACTOR` `agent` or `runner`): it hands the step back to you.

## 1. Under a standing permission

A standing permission is an entry of `openspec: [standing_permissions:]` that
the person recorded (`verification/FR-1140`). When its words begin the
command, run the command with no question, and write the use to the decision
log your session keeps: the entry's id, the command and why. You never add or
widen an entry: that file is the person's.

## 2. After an answer

Ask with `AskUserQuestion`, one question per command, and give the option
that grants it exactly the label `Yes, run it`:

```text
Run `COMMAND`? cmd:DIGEST
```

`COMMAND` is the whole Bash command, byte for byte. `DIGEST` is what this
prints, with no newline added to the command:

```bash
printf '%s' "$COMMAND" | shasum -a 256 | cut -c1-12
```

The hook's refusal prints the same question ready to ask. Say above the
question what the command changes and what a No leaves as it is.

An answer allows one run of that text. An edit, a second run or a newer
message from the person needs a new question. A "No", another label or
silence is not a grant: leave the command unrun and go on with other work.

## When another guard still refuses

A hook of the plugin cannot overrule a guard it does not own. Only after the
person answered `Yes, run it` to that exact command, run it in the person's
terminal tab, which is the person's own shell; a subagent and a loop session
never use the tab. A standing permission is no reason to use it: ask first.

## What each run leaves

- A row in `<git-common-dir>/gatehouse/command-runs.tsv`: time, session, tool
  use, digest, authority (`answer:ID` or `permission:ID`), command words. The
  hook writes it when it allows the run; for a run in the terminal tab check
  that the row is there, and add it when it is not.
- A gated `git commit` carries the trailer on a line of its own:
  `Approved-By: person` for an answer, `Approved-By: orchestrator` for a
  permission. The trailer is part of the command, so take the digest after
  you add it.
