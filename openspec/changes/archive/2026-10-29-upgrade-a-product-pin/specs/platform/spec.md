## ADDED Requirements

### Requirement: `platform/FR-075` — a pin bump runs in one command

`mix lagrange.upgrade <ref>` SHALL move the product's Lagrange pin to
`<ref>`, update its dependencies, run every upgrader that the product's
packages ship for the change between the old and the new ref, run the
product's precommit gate and write a commit message file holding the new
ref and the changes between the refs to the packages the product uses. It
SHALL NOT commit. With `--dry-run` it SHALL write no file.

#### Scenario: a pin bump rewrites a renamed module {#platform/FR-075/S1}
- **WHEN** the new ref renames a module the product calls and ships its upgrader
- **THEN** the product's call names the new module, the gate result is printed and the message file lists the rename

#### Scenario: a dry run writes nothing {#platform/FR-075/S2}
- **WHEN** the task runs with `--dry-run`
- **THEN** it prints the diff and the message, and no file changes
