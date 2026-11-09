## ADDED Requirements

### Requirement: `coding-loop/FR-247` - a coder turn loads only the tools a coder calls

The runner SHALL start every coder turn with `--tools` set to
`Read,Edit,Write,Bash,Grep,Glob,Skill,Monitor,TaskStop`, so the agent CLI
loads no other tool schema. The role prompt's `Tools:` line SHALL list the
same tools, and the reviewer request SHALL read its list from the same
module as the coder's.

#### Scenario: the coder's CLI arguments carry the allow-list {#coding-loop/FR-247/S1}
- **GIVEN** a change with one task and a scripted agent
- **WHEN** the runner starts the coder turn and the request becomes CLI arguments
- **THEN** the arguments hold `--tools` followed by `Read,Edit,Write,Bash,Grep,Glob,Skill,Monitor,TaskStop`, and the prompt's `Tools:` line names the same tools

#### Scenario: the reviewer's list is the role prompt's {#coding-loop/FR-247/S2}
- **GIVEN** the reviewer role
- **WHEN** its tool list is read from `Reviewer` and from the role prompt
- **THEN** both are `Read,Grep,Glob`
