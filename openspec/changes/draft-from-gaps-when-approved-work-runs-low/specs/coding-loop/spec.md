## ADDED Requirements

### Requirement: `coding-loop/FR-2131` - drafts are written from gaps when approved work runs low

When the summed `{tokens:}` of the startable open tasks of approved changes falls under the tokens the loop's seats
spent in the last 24 hours, the watch SHALL run a draft pass, at most once in 24 hours. The pass SHALL read the gaps of
each module the loop settings' `gap_sources:` list, in their order, and for each gap write one draft change with
`origin: gap`, run `mix openspec.check --fix` with it named and delete it when an error is left, until the drafts' estimates
reach twice the shortfall or the gaps end. It SHALL open one inbox item listing each kept draft with its estimate and
each deleted gap with its error, and SHALL approve nothing. With no `gap_sources:` it SHALL do nothing.

#### Scenario: a shortfall writes ready drafts and one item {#coding-loop/FR-2131/S1}
- **GIVEN** startable approved work of 100000 tokens, 300000 spent in the last 24 hours, and a gap source with five gaps whose drafts estimate 120000 each
- **WHEN** the watch ticks
- **THEN** it writes four drafts, each passing `mix openspec.check` with it named, opens one inbox item listing them, and approves none

#### Scenario: an unready draft is dropped and named {#coding-loop/FR-2131/S2}
- **GIVEN** the shortfall of S1 and a gap whose draft still fails `mix openspec.check` with it named after `--fix`
- **WHEN** the pass runs
- **THEN** that draft is deleted and the item names its gap and error

#### Scenario: one pass a day {#coding-loop/FR-2131/S3}
- **GIVEN** a pass that ran 3 hours ago and the shortfall of S1
- **WHEN** the watch ticks
- **THEN** no pass runs
