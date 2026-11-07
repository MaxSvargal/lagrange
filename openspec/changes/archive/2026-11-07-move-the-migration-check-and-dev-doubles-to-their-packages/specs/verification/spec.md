## ADDED Requirements

### Requirement: `verification/FR-1076` - a repository counts how often sessions read its agent docs

`mix gatehouse.docs_reads [--since <date>]` SHALL count, per file and per
section, the reads that Claude Code sessions of the repository made of
the files `.gatehouse.exs` names under `docs:` and of
`openspec/specs/*/spec.md`, and how many of them read the whole file. A
read SHALL be a `Read` call, or a shell `cat`, `head` or `sed -n` naming
the file. It SHALL read the transcripts under each directory of
`$CLAUDE_CONFIG_DIR/projects` (default `~/.claude/projects`) and of every
`--projects` flag whose name starts with the repository's escaped path,
SHALL print a table, and SHALL write nothing and never fail.

#### Scenario: reads from two config dirs {#verification/FR-1076/S1}
- **GIVEN** a fixture transcript with two `Read` calls of `docs/agents/testing.md` under one projects dir and one `sed -n 1,20p` of it under a second dir passed with `--projects`
- **WHEN** the task runs
- **THEN** it prints three reads of that file, two of them whole

#### Scenario: another repository's sessions {#verification/FR-1076/S2}
- **WHEN** a transcript directory's name starts with another repository's escaped path
- **THEN** its reads are not counted
