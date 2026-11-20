## ADDED Requirements

### Requirement: `verification/FR-1339` — a product's web layer prints dates through the kit

`Gatehouse.SourceRules.BespokeDate` SHALL report each line of code that calls `Calendar.strftime(` in the globs `source_rules: [bespoke_date: [sources:]]` names, by default each `*_web` app's `lib/` `.ex` and `.heex` files, naming `LagrangeWeb.Format.date/1` and `moment/1`. A moduledoc or a comment SHALL NOT be a finding.

#### Scenario: a hand-formatted date {#verification/FR-1339/S1}
- **GIVEN** a web app's live view and template that call `Calendar.strftime(`, and a non-web app that does too
- **WHEN** the rule runs over the web globs
- **THEN** it names the live view's and the template's lines, with `LagrangeWeb.Format`, and not the other app

#### Scenario: prose is not code {#verification/FR-1339/S2}
- **GIVEN** a module whose moduledoc and a comment name `Calendar.strftime(`
- **WHEN** the rule runs
- **THEN** it reports nothing

### Requirement: `verification/FR-1340` — the kit catalogue is read from source

`mix gatehouse.kit` SHALL print, for each module under the `kit: [paths:]` globs of `.gatehouse.exs` that defines a public function component, its name, its components as `<.name>` and the first paragraph of its `@moduledoc`, without compiling. A module with no function component, or whose `@moduledoc` is `false`, SHALL NOT be listed.

#### Scenario: a component module and a helper {#verification/FR-1340/S1}
- **GIVEN** a kit module with two public components, a private one and a non-component function, and a helper module with none
- **WHEN** `mix gatehouse.kit` runs
- **THEN** it prints the kit module, its two components and its first paragraph on one line, and not the helper

### Requirement: `verification/FR-1341` — a kit module states its purpose

`Gatehouse.Kit`, as a check, SHALL report each listed kit module whose `@moduledoc` is missing or empty, naming the module and its file.

#### Scenario: a kit module with no purpose {#verification/FR-1341/S1}
- **GIVEN** a kit module with an empty `@moduledoc`, one with none, one with a purpose and a hidden helper
- **WHEN** the check runs
- **THEN** it names the first two and not the others
