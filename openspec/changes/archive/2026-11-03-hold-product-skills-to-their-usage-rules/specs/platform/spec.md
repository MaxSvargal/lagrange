## MODIFIED Requirements

### Requirement: `platform/FR-075` — a pin bump runs in one command

`mix lagrange.upgrade <ref>` SHALL move the product's Lagrange pin to
`<ref>`, update its dependencies, run every upgrader that the product's
packages ship for the change between the old and the new ref, run
`mix usage_rules.sync --yes` in `dev` when the product's `mix.exs` holds a
`usage_rules:` config, run the product's precommit gate and write a commit
message file holding the new ref and the changes between the refs to the
packages the product uses. It SHALL NOT commit. With `--dry-run` it SHALL
write no file.

#### Scenario: a pin bump rewrites a renamed module {#platform/FR-075/S1}
- **WHEN** the new ref renames a module the product calls and ships its upgrader
- **THEN** the product's call names the new module, the gate result is printed and the message file lists the rename

#### Scenario: a dry run writes nothing {#platform/FR-075/S2}
- **WHEN** the task runs with `--dry-run`
- **THEN** it prints the diff and the message, and no file changes

#### Scenario: a pin bump resyncs the skills before the gate {#platform/FR-075/S3}
- **WHEN** the product's `mix.exs` holds a `usage_rules:` config and the shell exports `MIX_ENV=test`
- **THEN** `usage_rules.sync` runs in `dev` at the new pin, after the upgraders and before `precommit`

#### Scenario: a dry run plans the resync only where it would run {#platform/FR-075/S4}
- **WHEN** the task runs with `--dry-run`
- **THEN** the plan lists `usage_rules.sync` for a product with the config and not for one without, and nothing runs
