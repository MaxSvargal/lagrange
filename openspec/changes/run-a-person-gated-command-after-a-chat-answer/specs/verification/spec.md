## ADDED Requirements

### Requirement: `verification/FR-1139` - a person-gated command runs once on the person's answer to a question that names it

`openspec: [person_gated:]` in `.gatehouse.exs` SHALL accept a list of
word sequences. The plugin's `PreToolUse` hook on `Bash` SHALL treat a
command as person-gated when its words, at a command position (the start
of the command, or after `;`, `&&`, `||`, `|` or a newline, past leading
`VAR=value` words), begin with a listed sequence; a command that only
quotes, echoes or reads those words is not gated. The hook SHALL refuse a
gated command unless it is granted, and its refusal SHALL print the
question line to ask: the command and the token `cmd:` followed by the
command digest, the first 12 hex characters of the SHA-256 of the tool
input's `command`, byte for byte.

An answer SHALL grant a command when, in the session transcript named by
the input's `transcript_path`, after the last `user` line that holds
text, an `AskUserQuestion` question holds the exact command and exactly
one `cmd:` token, which is that command's digest, and its result maps
that question to the option labelled `Yes, run it`. The hook SHALL allow
a granted command and, in the same step, append a row
`time, session, tool_use_id, digest, authority, verb` to
`<git-common-dir>/gatehouse/command-runs.tsv`, where `authority` is
`answer:<tool_use_id>` and `verb` is the first two words of the command,
never the whole line. A row with the same `tool_use_id` and digest SHALL
make the grant spent.

#### Scenario: an answered command is allowed once {#verification/FR-1139/S1}
- **GIVEN** a gated sequence `mix lagrange.loop accept`, a transcript with a person's message, then an `AskUserQuestion` whose question holds `mix lagrange.loop accept add-x` and its `cmd:` digest, answered `Yes, run it`
- **WHEN** the hook receives that exact command
- **THEN** it allows it, and the ledger gains one row whose `authority` is `answer:` and the question's `tool_use_id`, and whose `verb` is `mix lagrange.loop`

#### Scenario: a replay is refused {#verification/FR-1139/S2}
- **GIVEN** the state after S1
- **WHEN** the hook receives the same command with the same transcript
- **THEN** it refuses naming a spent answer, and the ledger gains no row

#### Scenario: an edited command is refused {#verification/FR-1139/S3}
- **GIVEN** the transcript of S1 before the command ran
- **WHEN** the hook receives `mix lagrange.loop accept add-y`, or the answered command with one more space
- **THEN** it refuses, and prints the question line with that command's own digest

#### Scenario: no answer is refused with the line to ask {#verification/FR-1139/S4}
- **GIVEN** a transcript with no `AskUserQuestion`
- **WHEN** the hook receives `mix lagrange.loop accept add-x`
- **THEN** it refuses, and its message holds `mix lagrange.loop accept add-x` and `cmd:` followed by the digest of that command

#### Scenario: another answer does not grant {#verification/FR-1139/S5}
- **GIVEN** the question of S1 answered with any label other than `Yes, run it`, and separately a question holding two `cmd:` tokens answered `Yes, run it`
- **WHEN** the hook receives the command
- **THEN** it refuses in both cases

#### Scenario: a newer message ends the answer {#verification/FR-1139/S6}
- **GIVEN** the answered question of S1 and, after its result, a `user` line holding the person's text
- **WHEN** the hook receives the command
- **THEN** it refuses, and the ledger gains no row

#### Scenario: quoting the words is not gating {#verification/FR-1139/S7}
- **WHEN** the hook receives `echo "mix lagrange.loop accept add-x"`, `grep accept log.txt` and `git log --oneline`
- **THEN** each passes with no decision and the ledger gains no row

### Requirement: `verification/FR-1140` - only the main session uses a grant, and a standing permission is logged

The hook SHALL refuse a gated command, answered or not, when the input
holds `agent_id`, or when `GATEHOUSE_ACTOR` is `agent` or `runner`.
`openspec: [standing_permissions:]` in `.gatehouse.exs` SHALL accept
entries `%{id:, command:, recorded:}`; the hook SHALL allow, with no
question, a gated command from the main session whose words begin with a
permission's `command`, and SHALL append a ledger row whose `authority`
is `permission:<id>`. A gated command that commits (`git commit`) and is
allowed under a grant SHALL carry the trailer `Approved-By: person` when
the authority is an answer and `Approved-By: orchestrator` when it is a
permission; the hook SHALL refuse one whose message lacks it, naming the
trailer.

#### Scenario: a subagent is refused even with an answer {#verification/FR-1140/S1}
- **GIVEN** the answered question of `verification/FR-1139/S1` and an input that holds `agent_id`
- **WHEN** the hook receives the answered command
- **THEN** it refuses naming the subagent, and the ledger gains no row

#### Scenario: a loop actor is refused even with an answer or a permission {#verification/FR-1140/S2}
- **GIVEN** the answered question of `verification/FR-1139/S1` and a standing permission covering the command
- **WHEN** the hook receives the command with `GATEHOUSE_ACTOR=agent`, and again with `GATEHOUSE_ACTOR=runner`
- **THEN** it refuses both, and the ledger gains no row

#### Scenario: a standing permission runs with no question and is logged {#verification/FR-1140/S3}
- **GIVEN** a permission `%{id: "resume-held", command: ["mix", "lagrange.loop", "resume"], recorded: ~D[2026-11-07]}` and a transcript with no question
- **WHEN** the main session's hook receives `mix lagrange.loop resume add-x`
- **THEN** it allows it, and the ledger gains one row whose `authority` is `permission:resume-held`

#### Scenario: a permission does not cover another command {#verification/FR-1140/S4}
- **GIVEN** gated sequences `mix lagrange.loop accept` and `mix lagrange.loop reject`, and a permission whose `command` is `["mix", "lagrange.loop", "reject"]`
- **WHEN** the main session's hook receives `mix lagrange.loop accept add-x`, and then `mix lagrange.loop reject add-x`
- **THEN** the first is refused as an unanswered gated command, and the second is allowed with a `permission:` row

#### Scenario: a commit under a grant carries its trailer {#verification/FR-1140/S5}
- **GIVEN** `git commit` listed as gated, an answered question for the exact command, and a message without `Approved-By:`
- **WHEN** the hook receives it, and then the same command with `Approved-By: person` in the message and a fresh answer
- **THEN** the first is refused naming the trailer with the ledger unchanged, and the second is allowed; under a permission the required trailer is `Approved-By: orchestrator`

### Requirement: `verification/FR-1141` - a path list binds only its own repository

A list of protected paths or path patterns that guards a repository (a
product's protected paths, `readonly:`, `contract-guard.sh`'s contract
pattern) SHALL bind only a path inside its own repository: a checkout,
main or a worktree, of the repository whose git common directory holds
the list's file. The plugin SHALL ship `scripts/path-in-repo.sh
LIST_FILE PATH`, which resolves PATH to an absolute path through `..`
and symlinks, using the nearest existing ancestor when PATH does not
exist, exits 0 when it lies in such a checkout and 1 otherwise.
`contract-guard.sh` SHALL call it with the project's `.gatehouse.exs`
before matching its pattern, and `docs/agents/conventions.md` SHALL state
that a product's guard calls it before matching a pattern.

#### Scenario: a foreign repository's path is not matched {#verification/FR-1141/S1}
- **GIVEN** a product repository P whose list holds `openspec/specs/` and `.githooks/`, and a checkout L of another repository holding `openspec/specs/bytes.ceiling` and `.githooks/commit-msg`
- **WHEN** `path-in-repo.sh` runs with P's list file and each of those paths in L
- **THEN** it exits 1 for both, so a guard that calls it before matching does not refuse them

#### Scenario: the product's own denials hold {#verification/FR-1141/S2}
- **GIVEN** the repository P of S1 with a linked worktree under `.claude/worktrees/w`
- **WHEN** `path-in-repo.sh` runs with P's list file and `openspec/specs/x.md` in P's main checkout, in the worktree, and a path in P that does not exist yet
- **THEN** it exits 0 for each, and `contract-guard.sh` still exits 2 for P's `openspec/changes/c/contract.yaml`

#### Scenario: a foreign contract is not guarded {#verification/FR-1141/S3}
- **GIVEN** the session's project P and a checkout L of another repository holding `openspec/changes/c/contract.yaml`
- **WHEN** `contract-guard.sh` receives a write to L's file
- **THEN** it exits 0

#### Scenario: a path cannot hide its repository {#verification/FR-1141/S4}
- **GIVEN** P and L as above, a symlink in P pointing into L, and the path `P/openspec/../../L/openspec/specs/x.md`
- **WHEN** `path-in-repo.sh` runs with P's list file and each of them
- **THEN** it exits 1 for both
