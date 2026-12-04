## ADDED Requirements

### Requirement: `coding-loop/FR-2029` - the text steps run on a turn's files before its task commit

Before it commits a task, the loop SHALL run the gate steps that read only text (task_ledger, source_rules, gate_tree, text and format) on the files the turn changed, with no compile and within 10 s, and SHALL send each blocking finding back to the same coder session as a repair before the commit. Record lines the turn's own events determine SHALL be written by the loop.

#### Scenario: a missing ledger line is repaired before the commit {#coding-loop/FR-2029/S1}
- **GIVEN** a turn that ticks task 1.1 without its record lines
- **WHEN** the turn ends
- **THEN** the same session gets a repair naming the task_ledger finding within 10 s, and the task commit is made only after it passes
