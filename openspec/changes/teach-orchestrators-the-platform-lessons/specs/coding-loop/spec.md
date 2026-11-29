## ADDED Requirements

### Requirement: `coding-loop/FR-1900` - the orchestrator skill ships its lessons, a lane brief and the registers

The `lagrange-orchestrator` skill SHALL ship `references/lessons.md`,
`references/lane-brief.md` and `references/registers.md`, and its
SKILL.md SHALL name each of them, in its references list and in its
"Start of a session" steps for `lessons.md` and `registers.md`. Each
numbered lesson in `lessons.md` SHALL open with a bold rule and hold a
`Why:` line and a `How:` line. `lessons.md` SHALL end with a "Keep
learning" section that names `mix lagrange.lessons`, the bar for a new
lesson (a recurring or costly failure with evidence) and that a rule code
can enforce becomes a draft change instead. `lane-brief.md` SHALL write
its template through a quoted heredoc (`<<'EOF'`) and SHALL end the
template with the report's DONE or FAILED last line. No file of the skill
SHALL hold an IPv4 address or a path under `/home/`.

#### Scenario: the references ship and are named {#coding-loop/FR-1900/S1}
- **GIVEN** the plugin's skills directory
- **WHEN** the orchestrator skill checks run
- **THEN** the three files exist, SKILL.md names each, and its "Start of a session" section names `references/lessons.md` and `references/registers.md`

#### Scenario: every lesson has its why and how {#coding-loop/FR-1900/S2}
- **GIVEN** a copy of `lessons.md` whose lesson 3 lacks its `Why:` line
- **WHEN** the lesson shape check runs over the copy
- **THEN** it fails naming lesson 3 and `Why:`

#### Scenario: no host facts {#coding-loop/FR-1900/S3}
- **GIVEN** a copy of `lane-brief.md` with a line that holds an IPv4 address
- **WHEN** the skill checks run over the copy
- **THEN** they fail naming `lane-brief.md` and the address

### Requirement: `coding-loop/FR-1901` - the orchestrator's cycle checks delivery after a landing

The `lagrange-orchestrator` SKILL.md SHALL hold a "Delivery and effect"
section that compares each host's platform pin and deployed command with
main after a landing that changes a role, a gate or a host knob, names an
expected number with a check time, and traces upstream after three
stopgaps on one knob. The cycle's step that follows a landing SHALL name
that check, and the "Decide or ask" section SHALL say that a found defect
is fixed, not asked about.

#### Scenario: the cycle names the delivery check {#coding-loop/FR-1901/S1}
- **WHEN** the orchestrator skill checks read SKILL.md
- **THEN** a "Delivery and effect" section exists naming the pin, and the cycle step that names the proactive pass also names the delivery check
