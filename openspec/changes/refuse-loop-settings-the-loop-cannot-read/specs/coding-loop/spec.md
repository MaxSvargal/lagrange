## ADDED Requirements

### Requirement: `coding-loop/FR-10243` - the watch alerts once on settings it cannot read

The first watch tick that reads settings of the base the running code refuses SHALL open one item addressed to the
orchestrator, keyed `settings-unreadable:<repo>`, whose reason names the base's commit and the refusal, and SHALL
run `on_wait` with the `on_wait:` the file names; later ticks SHALL revise that item, not open another. The item SHALL
close on the first tick that reads the base's settings.

#### Scenario: one item until a readable tree lands {#coding-loop/FR-10243/S1}
- **GIVEN** a product whose `loop:` sets the reviewer on the coder's model
- **WHEN** the watch ticks twice, then a commit drops the reviewer and it ticks again
- **THEN** after the two ticks one item `settings-unreadable:<repo>` for the orchestrator names the commit and
  "both run on opus", and after the third tick none is open
